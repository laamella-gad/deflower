## Follows the 6502 control flow from the code entries, decoding the
## instructions it reaches into instruction areas, and registers the data
## a routine's parameter list says follows each jsr to it (InlineData).

import std/[options, sets, strutils, tables]
import mpu6502
import printing, subject, cross_references

proc registerInlineData*(subject: Subject, jsrAddress, start: int, routine: Routine): int =
  ## Registers the data a routine's parameter list (issue 0068) says follows
  ## the jsr at `jsrAddress`, from `start` on, and returns where the call
  ## returns to: after that data. Data a .flo line already declared there
  ## wins, and the call returns after it. Returns -1, with a warning, when
  ## the data doesn't fit: no terminator before memory the image doesn't
  ## load, or running into an area.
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
      amount = subject.countUntil(address, parameter.dataType.sizeInBytes, parameter.terminator)
      if amount == -1:
        subject.warn(jsrAddress, "no $" & hexDigits(parameter.terminator, 2) & " ends " & what &
            " after the jsr before memory the image doesn't load")
        return -1
    if parameter.lengthByte:
      if address >= memorySize or not subject.memory[address].loaded:
        subject.warn(jsrAddress, "the data after the jsr runs past the image")
        return -1
      amount = 1 + subject.byteAt(address)
    for i in 0 ..< amount:
      areas.add newDataArea(address, parameter.dataType, false, "", i, false, nil, parameter.terminator,
          parameter.lengthByte)
      address += parameter.dataType.sizeInBytes
    if parameter.name.len > 0:
      names.add parameter.name
  for a in start ..< address:
    if a >= memorySize or not subject.memory[a].loaded:
      subject.warn(jsrAddress, "the data after the jsr runs past the image")
      return -1
    let area = subject.peek(a)
    if area != nil and not area.isPlaceholder:
      subject.warn(jsrAddress, "the data after the jsr runs into " & (if area.isInstruction:
          "the instruction at " & asHexWord(area.address) else: "data at " & asHexWord(a)))
      return -1
  for area in areas:
    subject.registerArea(area)
  for area in areas:
    subject.addReturnAddress(area)
  if names.len > 0:
    subject.callComments[jsrAddress] = names.join(", ")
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
    subject.warn(entry.address, "code entry " & entryProblem)
    return
  let origin = subject.memory[entry.source].area
  if origin.isData:
    subject.warn(entry.source, "rta " & target & " goes into " & into)
    return
  let mnemonic = toLowerAscii($origin.instruction.opcode)
  if entry.fallsThrough and origin.instruction.opcode == Opcode.JSR:
    # Often a routine that reads inline data after its jsr (0068).
    subject.warn(entry.source, mnemonic & " returns into " & into & " at " & target)
  elif entry.fallsThrough:
    subject.warn(entry.source, "falls through into " & into & " at " & target)
  else:
    subject.warn(entry.source, mnemonic & " " & target & " goes into " & into)

proc flowRoot(subject: Subject, entry: CodeEntry): int =
  ## The code line the flow to `entry` started from, or -1.
  if entry.source == -1: entry.address else: subject.flowRoots.getOrDefault(entry.source, -1)

proc fromCodeLine(subject: Subject, entry: CodeEntry): string =
  ## Names the code line a flow came from, for a warning where it went
  ## wrong (issue 0136).
  let root = subject.flowRoot(entry)
  if root < 0 or root == entry.address: "" else: ", in the flow from the code line at " & asHexWord(root)

const suspectSteps = 8
  ## A brk, or a second illegal opcode, this few instructions after a flow's
  ## start says the flow went into data (issue 0105). One illegal opcode
  ## alone is no sign: programs use lax and the like.

proc countSteps(subject: Subject, entry: CodeEntry, decoded: Area) =
  ## Counts the instructions since the flow's last jsr, jmp, rta or code
  ## line, and warns there when a brk or a second illegal opcode comes soon
  ## after (issue 0105): a guessed entry wandering into graphics decodes
  ## those.
  let origin = if entry.source == -1: nil else: subject.memory[entry.source].area
  var start = entry
  var steps = 0
  var illegal = 0
  if origin != nil and origin.isInstruction and
      (entry.fallsThrough or origin.instruction.opcode notin {Opcode.JSR, Opcode.JMP}):
    if entry.source notin subject.flowSteps:
      return
    (start, steps, illegal) = subject.flowSteps[entry.source]
    inc steps
  if steps > suspectSteps:
    return
  let instruction = decoded.instruction
  if instruction.illegal:
    inc illegal
  subject.flowSteps[decoded.address] = (start, steps, illegal)
  if instruction.opcode != Opcode.BRK and illegal < 2:
    return
  if (start.source, start.address) in subject.suspectFlows:
    return
  subject.suspectFlows.incl (start.source, start.address)
  let found = (if instruction.opcode == Opcode.BRK: "brk" else: "a second illegal opcode, " &
      toLowerAscii($instruction.opcode) & ",") & " at " & asHexWord(decoded.address) &
      (if steps == 0: " right away" else: " after " & $steps & (if steps == 1: " instruction" else: " instructions")) &
      ": data?"
  if start.source == -1:
    subject.warn(start.address, "code entry reaches " & found)
  else:
    let source = subject.memory[start.source].area
    let what = if source.isData: "rta" else: toLowerAscii($source.instruction.opcode)
    subject.warn(start.source, what & " " & subject.targetText(start.address) & " reaches " & found)

proc runsIntoExistingArea(subject: Subject, entry: CodeEntry, address: int, instruction: Instruction): bool =
  ## Decoding started cleanly at a free address, but a 2- or 3-byte
  ## instruction's own length can still run into an address another area
  ## already owns - typically a .flo-declared data area (issue 0023). Don't
  ## disassemble into it: this is the mirror case of jumping straight into
  ## a non-code area, caught the same way. Running past the end of the
  ## memory the image loads (issue 0065) is refused too.
  for offset in 1 ..< instruction.addressingMode.totalBytes:
    if address + offset > 0xffff or not subject.memory[address + offset].loaded:
      subject.warn(address, "the instruction runs past the image, not decoded" & subject.fromCodeLine(entry))
      return true
    let existing = subject.memory[address + offset].area
    if instruction.opcode == Opcode.BIT and existing.isInstruction and existing.address == address + offset and
        existing.address + existing.size == address + instruction.addressingMode.totalBytes:
      # Issue 0145: a BIT skip whose hidden entry was traced first. The
      # outer instruction takes its bytes, and the hidden one stays traced.
      subject.hiddenEntries.incl existing.address
      for a in existing.address ..< existing.address + existing.size:
        subject.memory[a].area = nil
      continue
    if existing != nil and not existing.isPlaceholder:
      let what = if existing.isInstruction: "the instruction at " & asHexWord(existing.address)
                 else: "data at " & asHexWord(address + offset)
      subject.warn(address, "the instruction runs into " & what & ", not decoded" & subject.fromCodeLine(entry))
      return true
  false

proc absoluteOperand(subject: Subject, address: int): int =
  word(subject.memory[address + 1].data, subject.memory[address + 2].data)

proc relativeOperand(subject: Subject, address: int): int =
  branchTarget(address, subject.memory[address + 1].data)

proc hiddenInstruction(subject: Subject, outer: Area, address: int): Option[Instruction] =
  ## The instruction at `address`, inside the operand bytes of the bit in
  ## `outer`, when it ends where the bit ends: a BIT skip's hidden entry
  ## (issue 0145), as `$2c` before `lda #$03`. Other instructions keep the
  ## warning: a flow into one is more often a mistake.
  if outer.instruction.opcode != Opcode.BIT or address <= outer.address or address >= outer.address + outer.size:
    return
  let inner = instructionByNr[subject.memory[address].data]
  if inner.isSome and address + inner.get.addressingMode.totalBytes == outer.address + outer.size:
    return inner

proc traceHidden(subject: Subject, address: int, instruction: Instruction) =
  ## Follows the flow on from a hidden instruction (issue 0145), which keeps
  ## the bytes the outer instruction owns.
  if address in subject.hiddenEntries:
    return
  subject.hiddenEntries.incl address
  let next = (address + instruction.addressingMode.totalBytes) and 0xffff
  case instruction.opcode
  of Opcode.RTS, Opcode.RTI, Opcode.BRK:
    discard
  of Opcode.BCC, Opcode.BCS, Opcode.BEQ, Opcode.BMI, Opcode.BNE, Opcode.BPL, Opcode.BVC, Opcode.BVS:
    subject.addPotentialCodeLocation(subject.relativeOperand(address), true, address)
    subject.addPotentialCodeLocation(next, false, address)
  else:
    subject.addPotentialCodeLocation(next, false, address)

proc markFree(subject: Subject, address: int, dataType: DataType) =
  ## Marks a pointer at `address` as data, unless an area already covers it
  ## or the image doesn't load it (issue 0140): then it only has its label.
  let existing = subject.peek(address)
  let loaded = subject.memory[address].loaded and
      (dataType.sizeInBytes == 1 or subject.memory[address + 1].loaded)
  if loaded and (existing == nil or existing.isPlaceholder):
    subject.registerArea(newDataArea(address, dataType, false, "", 0))

const branchFlags = [(Opcode.BEQ, Opcode.BNE), (Opcode.BCS, Opcode.BCC), (Opcode.BMI, Opcode.BPL),
    (Opcode.BVS, Opcode.BVC)]
  ## The branches by the flag they test: taken when it is set, when clear.

proc opposite(a, b: Opcode): bool =
  (a, b) in branchFlags or (b, a) in branchFlags

proc decidedBranch(subject: Subject, entry: CodeEntry, opcode: Opcode): int =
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
  if previous.opcode in {Opcode.LDA, Opcode.LDX, Opcode.LDY} and
      previous.addressingMode == AddressingMode.Immediate and entry.source notin subject.refersNames:
    let value = subject.byteAt(entry.source + 1)
    let taken = case opcode
      of Opcode.BEQ: value == 0
      of Opcode.BNE: value != 0
      of Opcode.BMI: value >= 0x80
      of Opcode.BPL: value < 0x80
      else: return -1
    return ord(taken)
  if opposite(previous.opcode, opcode):
    return 1
  -1

proc undecide(subject: Subject, address: int) =
  ## Traces the flow a decided branch skipped, which is real after all.
  let skipped = subject.decidedBranches[address].skipped
  subject.decidedBranches.del address
  subject.memory[address].area.alwaysTaken = false
  subject.addPotentialCodeLocation(skipped.address, not skipped.fallsThrough, address)

proc undecideSelfModified(subject: Subject): bool =
  ## Undecides the branches whose immediate load has an operand that traced
  ## code writes: the image holds the value it had when it was taken.
  var loads: Table[int, int]
  for address, branch in subject.decidedBranches:
    if branch.load != -1:
      loads[branch.load + 1] = address
  if loads.len == 0:
    return false
  var undecided: seq[int]
  for location in subject.memory:
    let writer = location.area
    if writer.isInstruction and writer.address == location.address and writer.instruction.changesTarget:
      let target = writer.target(subject)
      if target in loads and loads[target] notin undecided:
        undecided.add loads[target]
  for address in undecided:
    subject.undecide(address)
  undecided.len > 0

proc analyseCodeFlow(subject: Subject, entry: CodeEntry) =
  let startAddress = entry.address
  let memoryLocation = subject.memory[startAddress]
  let area = memoryLocation.area
  if area != nil and area.isInstruction and area.address == startAddress and startAddress in subject.decidedBranches:
    # Another flow reaches a decided branch, so the flag isn't known after
    # all: trace what it skipped (issues 0144, 0155).
    subject.undecide(startAddress)
    return
  if area != nil and not area.isPlaceholder:
    # Issue 0077: a virtual area, like a KERNAL routine, is code that isn't
    # in the image, so calling it is fine.
    if area.isData and not area.isVirtual:
      # Issue 0151: an included code line the file's own data line covers
      # lost on purpose, as an overlapped included data line does.
      if not (entry.source == -1 and entry.included and not area.included):
        subject.warnFlow(entry, "data", "is data")
    elif area.isData and area.included and entry.source == -1 and not entry.included:
      # Issue 0141: an included virtual area, like the KERNAL ROM, over the
      # program's own code, which then isn't traced.
      subject.warn(startAddress, "code entry is in the included virtual area " & asHexWord(area.arrayStart) &
          "-" & asHexWord(subject.endOfArray(area)) & ", not traced")
    elif area.isInstruction and area.address != startAddress:
      let hidden = subject.hiddenInstruction(area, startAddress)
      if hidden.isSome:
        subject.traceHidden(startAddress, hidden.get)
        return
      let instruction = "the instruction at " & asHexWord(area.address)
      subject.warnFlow(entry, "the middle of " & instruction, "is inside " & instruction)
    return
  if not memoryLocation.loaded:
    # Issue 0065: what is there at run time isn't in the image, so there is
    # nothing to decode. The target keeps its label; one from the .flo file
    # says the user knows what is there.
    if memoryLocation.label == nil or memoryLocation.label.auto:
      subject.warnFlow(entry, "memory the image doesn't load", "is memory the image doesn't load")
    return
  let opcodeEntry = instructionByNr[memoryLocation.data]
  let address = memoryLocation.address
  if opcodeEntry.isNone:
    subject.warn(address, "jam ($" & hexDigits(memoryLocation.data, 2) & "), not decoded" & subject.fromCodeLine(entry))
    return
  let instruction = opcodeEntry.get
  if subject.runsIntoExistingArea(entry, address, instruction):
    return
  let decoded = newInstructionArea(address, instruction)
  subject.registerArea(decoded)
  let root = subject.flowRoot(entry)
  if root >= 0:
    subject.flowRoots[address] = root
  subject.countSteps(entry, decoded)
  let next = (address + instruction.addressingMode.totalBytes) and 0xffff
  case instruction.opcode
  of Opcode.RTS, Opcode.RTI, Opcode.BRK:
    discard
  of Opcode.JSR:
    let target = subject.absoluteOperand(address)
    var returnAddress = next
    let routine = subject.routines.getOrDefault(target, nil)
    if routine != nil:
      returnAddress = subject.registerInlineData(address, returnAddress, routine)
      if returnAddress != -1 and routine.parameters.len > 0:
        subject.callsByReturnAddress[returnAddress] = address
    if returnAddress != -1 and (routine == nil or not routine.noReturn):
      subject.addPotentialCodeLocation(returnAddress, false, address)
    subject.addCallTarget(target, address)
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
        subject.warn(address, "jmp (" & asHexWord(addrLocation) & ") reads its high byte from " &
            asHexWord(highLocation) & ", not " & asHexWord((addrLocation + 1) and 0xffff) & ", as the 6502 does")
        subject.ensureLabelled(highLocation, "a", address)
        subject.markFree(addrLocation, dtByte)
        subject.markFree(highLocation, dtByte)
      if subject.memory[addrLocation].loaded and subject.memory[highLocation].loaded:
        subject.addPotentialCodeLocation(word(subject.byteAt(addrLocation), subject.byteAt(highLocation)), true,
            address)
    else:
      subject.addPotentialCodeLocation(subject.absoluteOperand(address), true, address)
  of Opcode.BCC, Opcode.BCS, Opcode.BEQ, Opcode.BMI, Opcode.BNE, Opcode.BPL, Opcode.BVC, Opcode.BVS:
    let target = subject.relativeOperand(address)
    let load = if subject.memory[entry.source.max(0)].area.isInstruction and
        subject.memory[entry.source.max(0)].area.instruction.opcode in {Opcode.LDA, Opcode.LDX, Opcode.LDY}:
      entry.source else: -1
    case subject.decidedBranch(entry, instruction.opcode)
    of 1:
      decoded.alwaysTaken = true
      subject.decidedBranches[address] = DecidedBranch(load: load,
          skipped: CodeEntry(address: next, source: address, fallsThrough: true))
      subject.addPotentialCodeLocation(target, true, address)
    of 0:
      subject.decidedBranches[address] = DecidedBranch(load: load,
          skipped: CodeEntry(address: target, source: address, fallsThrough: false))
      subject.labelBranchTarget(target)
      subject.addPotentialCodeLocation(next, false, address)
    else:
      subject.addPotentialCodeLocation(target, true, address)
      subject.addPotentialCodeLocation(next, false, address)
  else:
    # Every control-flow instruction has its own case above, so an absolute
    # operand here is a data reference.
    if instruction.addressingMode in {AddressingMode.Absolute, AddressingMode.AbsoluteX, AddressingMode.AbsoluteY}:
      subject.labelDataReference(subject.absoluteOperand(address), address)
    subject.addPotentialCodeLocation(next, false, address)

proc analyseCodeFlows*(subject: Subject) =
  ## Traces until no flow is left, also the ones decided branches skipped
  ## that turn out to be real.
  while true:
    while subject.potentialCodeLocations.len > 0:
      subject.analyseCodeFlow(subject.potentialCodeLocations.pop())
    if not subject.undecideSelfModified():
      break
