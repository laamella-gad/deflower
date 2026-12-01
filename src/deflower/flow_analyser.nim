## Follows the 6502 control flow from the code entries, decoding the
## instructions it reaches into instruction areas, and registers the data
## a routine's parameter list says follows each jsr to it (InlineData).
## Also records the banked flow targets (`usedBanked`) and, for the code
## it ends with, `operandWriters`.

import std/[algorithm, options, sets, strutils, tables]
import mpu6502
import printing, subject

type
  DecidedBranch = object
    ## A branch the instruction before it decides (issues 0144, 0155), and
    ## the flow not traced from it: its fall-through when it is always
    ## taken, its target when never. That flow is traced after all when
    ## another flow reaches the branch, or when code writes the operand of
    ## the immediate load that decided it.
    skipped: CodeEntry
    load: int
      ## The address of the immediate load, or -1 for a branch decided by
      ## the branch before it.

  Tracer = ref object
    ## The state of one trace of a Subject (issue 0192).
    subject: Subject
    entries: seq[CodeEntry]
      ## A stack of the flows still to trace: the last one is traced first.
    flowRoots: Table[int, int]
      ## The code line each decoded instruction's flow started from (issue
      ## 0136), for the warnings.
    flowSteps: Table[int, (CodeEntry, int, int)]
      ## For each decoded instruction, the jsr, jmp, rta or code line its
      ## flow last started from, the instructions since and the illegal
      ## opcodes among them (issue 0105).
    suspectFlows: HashSet[(int, int)]
      ## The flow starts (source, address) already warned about as reaching
      ## a brk or an illegal opcode soon.
    decidedBranches: Table[int, DecidedBranch]
      ## The branches the instruction before them decides (issues 0144,
      ## 0155), by address.

proc registerInlineData(t: Tracer, jsrAddress, start: int, routine: Routine): int =
  ## Registers the data a routine's parameter list (issue 0068) says follows
  ## the jsr at `jsrAddress`, from `start` on, and returns where the call
  ## returns to: after that data. Data a .flo line already declared there
  ## wins, and the call returns after it. Returns -1, with a warning, when
  ## the data doesn't fit: no terminator before memory the image doesn't
  ## load, or running into an area.
  let subject = t.subject
  if routine.parameters.len == 0:
    return start
  let existing = if start < memorySize: subject.peek(start) else: nil
  if existing.isData and not existing.isPlaceholder and not existing.isVirtual:
    var finish = start
    while finish < memorySize and subject.peek(finish).isData and not subject.peek(finish).isPlaceholder and
        not subject.peek(finish).isVirtual:
      inc finish
    return finish
  var areas: seq[Area]
  var names: seq[string]
  var address = start
  for parameter in routine.parameters:
    let what = if parameter.name.len > 0: parameter.name else: $parameter.dataType
    var amount = parameter.amount
    if parameter.terminator != -1:
      amount = subject.image.countUntil(address, parameter.dataType.sizeInBytes, parameter.terminator)
      if amount == -1:
        subject.diagnostics.warn(jsrAddress, "no $" & hexDigits(parameter.terminator, 2) & " ends " & what &
            " after the jsr before memory the image doesn't load")
        return -1
    if parameter.lengthByte:
      if address >= memorySize or not subject.image.loaded[address]:
        subject.diagnostics.warn(jsrAddress, "the data after the jsr runs past the image")
        return -1
      amount = 1 + subject.image.byteAt(address)
    for i in 0 ..< amount:
      areas.add newDataArea(address, parameter.dataType, false, "", i, ownOrigin, nil, parameter.terminator,
          parameter.lengthByte)
      address += parameter.dataType.sizeInBytes
    if parameter.name.len > 0:
      names.add parameter.name
  for a in start ..< address:
    if a >= memorySize or not subject.image.loaded[a]:
      subject.diagnostics.warn(jsrAddress, "the data after the jsr runs past the image")
      return -1
    let area = subject.peek(a)
    if area != nil and not area.isPlaceholder:
      subject.diagnostics.warn(jsrAddress, "the data after the jsr runs into " & (if area.isInstruction:
          "the instruction at " & asHexWord(area.address) else: "data at " & asHexWord(a)))
      return -1
  for area in areas:
    subject.registerArea(area)
  for area in areas:
    subject.addReturnAddress(t.entries, area)
  if names.len > 0:
    subject.facts.callParameters[jsrAddress] = names
  address

proc targetText(subject: Subject, address: int): string =
  ## A flow target for a warning: "$3013 (l3013)".
  result = asHexWord(address)
  var label = subject.memory[address].labelName
  if label.len == 0 and subject.memory[address].area != nil:
    label = subject.memory[address].area.labelFor(address, subject)
  if label.len > 0:
    result.add " (" & label & ")"

proc warnFlow(subject: Subject, entry: CodeEntry, into, entryProblem: string) =
  ## Warns about flow into memory that isn't code to decode (issue 0077),
  ## at the instruction the flow comes from, or at a .flo code entry.
  let target = subject.targetText(entry.address)
  if entry.source == -1:
    subject.diagnostics.warn(entry.address, "code entry " & entryProblem)
    return
  let origin = subject.memory[entry.source].area
  if origin.isData:
    subject.diagnostics.warn(entry.source, "rta " & target & " goes into " & into)
    return
  let mnemonic = toLowerAscii($origin.instruction.opcode)
  if entry.fallsThrough and origin.instruction.opcode == Opcode.JSR:
    # Often a routine that reads inline data after its jsr (0068).
    subject.diagnostics.warn(entry.source, mnemonic & " returns into " & into & " at " & target)
  elif entry.fallsThrough:
    subject.diagnostics.warn(entry.source, "falls through into " & into & " at " & target)
  else:
    subject.diagnostics.warn(entry.source, mnemonic & " " & target & " goes into " & into)

proc flowRoot(t: Tracer, entry: CodeEntry): int =
  ## The code line the flow to `entry` started from, or -1.
  if entry.source == -1: entry.address else: t.flowRoots.getOrDefault(entry.source, -1)

proc fromCodeLine(t: Tracer, entry: CodeEntry): string =
  ## Names the code line a flow came from, for a warning where it went
  ## wrong (issue 0136).
  let root = t.flowRoot(entry)
  if root < 0 or root == entry.address: "" else: ", in the flow from the code line at " & asHexWord(root)

const suspectSteps = 8
  ## A brk, or a second illegal opcode, this few instructions after a flow's
  ## start says the flow went into data (issue 0105). One illegal opcode
  ## alone is no sign: programs use lax and the like.

proc countSteps(t: Tracer, entry: CodeEntry, decoded: Area) =
  ## Counts the instructions since the flow's last jsr, jmp, rta or code
  ## line, and warns there when a brk or a second illegal opcode comes soon
  ## after (issue 0105): a guessed entry wandering into graphics decodes
  ## those.
  let subject = t.subject
  let origin = if entry.source == -1: nil else: subject.memory[entry.source].area
  var start = entry
  var steps = 0
  var illegal = 0
  if origin != nil and origin.isInstruction and
      (entry.fallsThrough or origin.instruction.opcode notin {Opcode.JSR, Opcode.JMP}):
    if entry.source notin t.flowSteps:
      return
    (start, steps, illegal) = t.flowSteps[entry.source]
    inc steps
  if steps > suspectSteps:
    return
  let instruction = decoded.instruction
  if instruction.illegal:
    inc illegal
  t.flowSteps[decoded.address] = (start, steps, illegal)
  if instruction.opcode != Opcode.BRK and illegal < 2:
    return
  if (start.source, start.address) in t.suspectFlows:
    return
  t.suspectFlows.incl (start.source, start.address)
  let found = (if instruction.opcode == Opcode.BRK: "brk" else: "a second illegal opcode, " &
      toLowerAscii($instruction.opcode) & ",") & " at " & asHexWord(decoded.address) &
      (if steps == 0: " right away" else: " after " & $steps & (if steps == 1: " instruction" else: " instructions")) &
      ": data?"
  if start.source == -1:
    subject.diagnostics.warn(start.address, "code entry reaches " & found)
  else:
    let source = subject.memory[start.source].area
    let what = if source.isData: "rta" else: toLowerAscii($source.instruction.opcode)
    subject.diagnostics.warn(start.source, what & " " & subject.targetText(start.address) & " reaches " & found)

proc runsIntoExistingArea(t: Tracer, entry: CodeEntry, address: int, instruction: Instruction): bool =
  ## Decoding started cleanly at a free address, but a 2- or 3-byte
  ## instruction's own length can still run into an address another area
  ## already owns - typically a .flo-declared data area (issue 0023). Don't
  ## disassemble into it: this is the mirror case of jumping straight into
  ## a non-code area, caught the same way. Running past the end of the
  ## memory the image loads (issue 0065) is refused too.
  let subject = t.subject
  for offset in 1 ..< instruction.addressingMode.totalBytes:
    if address + offset > 0xffff or not subject.image.loaded[address + offset]:
      subject.diagnostics.warn(address, "the instruction runs past the image, not decoded" & t.fromCodeLine(entry))
      return true
    let existing = subject.memory[address + offset].area
    if instruction.opcode == Opcode.BIT and existing.isInstruction and existing.address == address + offset and
        existing.address + existing.size == address + instruction.addressingMode.totalBytes:
      # Issue 0145: a BIT skip whose hidden entry was traced first. The
      # outer instruction takes its bytes, and the hidden one stays traced.
      subject.facts.hiddenEntries.incl existing.address
      for a in existing.address ..< existing.address + existing.size:
        subject.memory[a].area = nil
      continue
    if existing != nil and not existing.isPlaceholder:
      let what = if existing.isInstruction: "the instruction at " & asHexWord(existing.address)
                 else: "data at " & asHexWord(address + offset)
      subject.diagnostics.warn(address, "the instruction runs into " & what & ", not decoded" & t.fromCodeLine(entry))
      return true
  false

proc absoluteOperand(subject: Subject, address: int): int =
  word(subject.image.byteAt(address + 1), subject.image.byteAt(address + 2))

proc relativeOperand(subject: Subject, address: int): int =
  branchTarget(address, subject.image.byteAt(address + 1))

proc hiddenInstruction(subject: Subject, outer: Area, address: int): Option[Instruction] =
  ## The instruction at `address`, inside the operand bytes of the bit in
  ## `outer`, when it ends where the bit ends: a BIT skip's hidden entry
  ## (issue 0145), as `$2c` before `lda #$03`. Other instructions keep the
  ## warning: a flow into one is more often a mistake.
  if outer.instruction.opcode != Opcode.BIT or address <= outer.address or address >= outer.address + outer.size:
    return
  let inner = instructionByNr[subject.image.byteAt(address)]
  if inner.isSome and address + inner.get.addressingMode.totalBytes == outer.address + outer.size:
    return inner

proc traceHidden(t: Tracer, address: int, instruction: Instruction) =
  ## Follows the flow on from a hidden instruction (issue 0145), which keeps
  ## the bytes the outer instruction owns.
  let subject = t.subject
  if address in subject.facts.hiddenEntries:
    return
  subject.facts.hiddenEntries.incl address
  let next = (address + instruction.addressingMode.totalBytes) and 0xffff
  if instruction.opcode in {Opcode.RTS, Opcode.RTI, Opcode.BRK}:
    return
  if instruction.addressingMode == AddressingMode.Relative:
    subject.addPotentialCodeLocation(t.entries, subject.relativeOperand(address), true, address)
  subject.addPotentialCodeLocation(t.entries, next, false, address)

proc markFree(subject: Subject, address: int, dataType: DataType) =
  ## Marks a pointer at `address` as data, unless an area already covers it
  ## or the image doesn't load it (issue 0140): then it only has its label.
  let existing = subject.peek(address)
  let loaded = subject.image.loaded[address] and
      (dataType.sizeInBytes == 1 or subject.image.loaded[address + 1])
  if loaded and (existing == nil or existing.isPlaceholder):
    subject.registerArea(newDataArea(address, dataType, false, "", 0))

func opposite(a, b: Instruction): bool =
  ## True for two different branches on the same flag.
  a.addressingMode == AddressingMode.Relative and b.addressingMode == AddressingMode.Relative and
      a.opcode != b.opcode and a.flagsRead == b.flagsRead

proc decidedBranch(subject: Subject, entry: CodeEntry, branch: Instruction): int =
  ## 1 when the instruction the flow falls through from decides that the
  ## branch it reaches is always taken, 0 when never, -1 when it doesn't
  ## decide it (issues 0144, 0155): an immediate load sets Z and N, and a
  ## branch on the same flag with the opposite condition wasn't taken.
  if not entry.fallsThrough or entry.source < 0:
    return -1
  let before = subject.memory[entry.source].area
  if before == nil or not before.isInstruction:
    return -1
  let previous = before.instruction
  if previous.isImmediateLoad and entry.source notin subject.refersNames:
    let value = subject.image.byteAt(entry.source + 1)
    let taken = case branch.opcode
      of Opcode.BEQ: value == 0
      of Opcode.BNE: value != 0
      of Opcode.BMI: value >= 0x80
      of Opcode.BPL: value < 0x80
      else: return -1
    return ord(taken)
  if opposite(previous, branch):
    return 1
  -1

proc undecide(t: Tracer, address: int) =
  ## Traces the flow a decided branch skipped, which is real after all.
  let subject = t.subject
  let skipped = t.decidedBranches[address].skipped
  t.decidedBranches.del address
  subject.memory[address].area.alwaysTaken = false
  subject.addPotentialCodeLocation(t.entries, skipped.address, not skipped.fallsThrough, address)

proc undecideSelfModified(t: Tracer, writers: Table[int, seq[int]]): bool =
  ## Undecides the branches whose immediate load has an operand that traced
  ## code writes (`writers`, by `findOperandWriters`): the image holds the
  ## value it had when it was taken. In the order of their first writers.
  var undecided: seq[(int, int)]
  for address, branch in t.decidedBranches:
    if branch.load != -1 and branch.load in writers:
      undecided.add (writers[branch.load][0], address)
  undecided.sort()
  for (_, address) in undecided:
    t.undecide(address)
  undecided.len > 0

proc analyseCodeFlow(t: Tracer, entry: CodeEntry) =
  let subject = t.subject
  let startAddress = entry.address
  let memoryLocation = subject.memory[startAddress]
  let area = memoryLocation.area
  if area != nil and area.isInstruction and area.address == startAddress and startAddress in t.decidedBranches:
    # Another flow reaches a decided branch, so the flag isn't known after
    # all: trace what it skipped (issues 0144, 0155).
    t.undecide(startAddress)
    return
  if area != nil and not area.isPlaceholder:
    # Issue 0077: a virtual area, like a KERNAL routine, is code that isn't
    # in the image, so calling it is fine.
    # A code line that loses to a data line isn't here (issue 0151), and
    # `settleAnnotations` warns about one in an included virtual area (issue
    # 0141).
    if area.isData and not area.isVirtual:
      subject.warnFlow(entry, "data", "is data")
    elif area.isInstruction and area.address != startAddress:
      let hidden = subject.hiddenInstruction(area, startAddress)
      if hidden.isSome:
        t.traceHidden(startAddress, hidden.get)
        return
      let instruction = "the instruction at " & asHexWord(area.address)
      subject.warnFlow(entry, "the middle of " & instruction, "is inside " & instruction)
    return
  if not subject.image.loaded[startAddress]:
    # Issue 0065: what is there at run time isn't in the image, so there is
    # nothing to decode. The target keeps its label; one from the .flo file
    # says the user knows what is there.
    if memoryLocation.label == nil or memoryLocation.label.auto:
      subject.warnFlow(entry, "memory the image doesn't load", "is memory the image doesn't load")
    return
  let opcodeEntry = instructionByNr[subject.image.byteAt(startAddress)]
  let address = memoryLocation.address
  if opcodeEntry.isNone:
    subject.diagnostics.warn(address, "jam ($" & hexDigits(subject.image.byteAt(startAddress), 2) & "), not decoded" & t.fromCodeLine(entry))
    return
  let instruction = opcodeEntry.get
  if t.runsIntoExistingArea(entry, address, instruction):
    return
  let decoded = newInstructionArea(address, instruction)
  subject.registerArea(decoded)
  let root = t.flowRoot(entry)
  if root >= 0:
    t.flowRoots[address] = root
  t.countSteps(entry, decoded)
  let next = (address + instruction.addressingMode.totalBytes) and 0xffff
  case instruction.opcode
  of Opcode.RTS, Opcode.RTI, Opcode.BRK:
    discard
  of Opcode.JSR:
    let target = subject.absoluteOperand(address)
    var returnAddress = next
    let routine = subject.routines.getOrDefault(target, nil)
    if routine != nil:
      returnAddress = t.registerInlineData(address, returnAddress, routine)
      if returnAddress != -1 and routine.parameters.len > 0:
        subject.facts.callsByReturnAddress[returnAddress] = address
    if returnAddress != -1 and (routine == nil or not routine.noReturn):
      subject.addPotentialCodeLocation(t.entries, returnAddress, false, address)
    subject.addCallTarget(t.entries, target, address)
  of Opcode.JMP:
    if instruction.addressingMode == AddressingMode.Indirect:
      # The operand is where the destination address is stored, not the
      # destination: mark that location as an addr and follow the address
      # stored there. A pointer a .flo line already declared, like a virtual
      # KERNAL vector, keeps its area, and one the image doesn't load holds
      # no address to follow and only gets a label.
      let addrLocation = subject.absoluteOperand(address)
      let highLocation = pointerHighByte(addrLocation)
      subject.ensureLabelled(addrLocation, "a", address)
      if highLocation == addrLocation + 1:
        subject.markFree(addrLocation, dtAddr)
      else:
        # Issue 0139: the 6502 doesn't carry into the pointer's high byte,
        # so the two bytes are a page apart.
        subject.diagnostics.warn(address, "jmp (" & asHexWord(addrLocation) & ") reads its high byte from " &
            asHexWord(highLocation) & ", not " & asHexWord((addrLocation + 1) and 0xffff) & ", as the 6502 does")
        subject.ensureLabelled(highLocation, "a", address)
        subject.markFree(addrLocation, dtByte)
        subject.markFree(highLocation, dtByte)
      if subject.image.loaded[addrLocation] and subject.image.loaded[highLocation]:
        subject.addPotentialCodeLocation(t.entries, word(subject.image.byteAt(addrLocation), subject.image.byteAt(highLocation)), true,
            address)
    else:
      subject.addPotentialCodeLocation(t.entries, subject.absoluteOperand(address), true, address)
  of Opcode.BCC, Opcode.BCS, Opcode.BEQ, Opcode.BMI, Opcode.BNE, Opcode.BPL, Opcode.BVC, Opcode.BVS:
    let target = subject.relativeOperand(address)
    let load = if subject.memory[entry.source.max(0)].area.isInstruction and
        subject.memory[entry.source.max(0)].area.instruction.isImmediateLoad:
      entry.source else: -1
    case subject.decidedBranch(entry, instruction)
    of 1:
      decoded.alwaysTaken = true
      t.decidedBranches[address] = DecidedBranch(load: load,
          skipped: CodeEntry(address: next, source: address, fallsThrough: true))
      subject.addPotentialCodeLocation(t.entries, target, true, address)
    of 0:
      t.decidedBranches[address] = DecidedBranch(load: load,
          skipped: CodeEntry(address: target, source: address, fallsThrough: false))
      subject.labelBranchTarget(target)
      subject.addPotentialCodeLocation(t.entries, next, false, address)
    else:
      subject.addPotentialCodeLocation(t.entries, target, true, address)
      subject.addPotentialCodeLocation(t.entries, next, false, address)
  else:
    # Every control-flow instruction has its own case above, so an absolute
    # operand here is a data reference.
    if instruction.addressingMode in {AddressingMode.Absolute, AddressingMode.AbsoluteX, AddressingMode.AbsoluteY}:
      subject.labelDataReference(subject.absoluteOperand(address), address)
    subject.addPotentialCodeLocation(t.entries, next, false, address)

proc analyseCodeFlows*(subject: Subject) =
  ## Traces from the code entries until no flow is left, also the ones
  ## decided branches skipped that turn out to be real.
  let t = Tracer(subject: subject, entries: subject.codeEntries)
  while true:
    while t.entries.len > 0:
      t.analyseCodeFlow(t.entries.pop())
    # The code grows with every rerun, so the writers are found again; the
    # last time, for the code that stays, they are the fact.
    let writers = subject.findOperandWriters()
    if not t.undecideSelfModified(writers):
      subject.facts.operandWriters = writers
      break
