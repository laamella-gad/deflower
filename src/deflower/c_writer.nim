## Writes <flo name>_out/<binary>.c with `--c` (issue 0158): one C statement
## per instruction on the macros of m6502.h, a function per routine, the
## labels as address defines and the loaded memory as segments to copy in.
## Flags nothing reads aren't computed (issue 0160), computed jumps go through
## a dispatcher (issue 0159), and loops and stack resets call the port's hooks
## (issues 0161, 0162).

import std/[algorithm, options, os, sequtils, sets, strutils, sugar, tables]
import mpu6502
import printing, subject, result_writer, cross_references

const header* = staticRead("c/m6502.h")
  ## m6502.h, written next to each .c.

type
  Flag = enum
    fC, fZ, fN, fV
  Flags = set[Flag]

  Exit = enum
    exNone       ## the flow only goes on in `next`, or an rti
    exReturn     ## an rts: the flags go back to the callers
    exUnknown    ## anything can happen next

  Flow = object
    ## Where the flow goes after an instruction.
    next: seq[int]
      ## The addresses it goes on at; -1 for somewhere unknown.
    call: int
      ## The routine a jsr calls, or -1.
    callUnknown: bool
      ## True for a jsr to a banked name, unloaded memory or a written address.
    after: int
      ## Where the flow goes on after the jsr returns, or -1.
    exit: Exit

const
  keywords = ["auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else", "enum",
      "extern", "float", "for", "goto", "if", "inline", "int", "long", "register", "restrict", "return", "short",
      "signed", "sizeof", "static", "struct", "switch", "typedef", "union", "unsigned", "void", "volatile", "while",
      "main", "a", "x", "y", "sp", "c", "z", "n", "v", "d", "i", "jsr", "rts", "rti", "MEM", "ZPX", "ZPY", "INDX",
      "INDY", "UNTRANSLATED", "abort", "exit", "printf", "puts", "putchar", "malloc", "calloc", "realloc", "free",
      "memcpy", "memmove", "memset", "memcmp", "strlen", "strcpy", "strncpy", "strcmp", "strncmp", "strcat", "abs",
      "labs", "sqrt", "sin", "cos", "tan", "exp", "log", "pow", "floor", "ceil", "round", "fabs", "rand", "srand",
      "time", "clock", "signal", "raise", "setjmp", "longjmp"]
    ## Names a label can't have in the C: the language's, m6502.h's, main and
    ## the library functions gcc knows without a declaration.
  immediates = {Opcode.LDA, Opcode.LDX, Opcode.LDY, Opcode.AND, Opcode.ORA, Opcode.EOR, Opcode.ADC, Opcode.SBC,
      Opcode.CMP, Opcode.CPX, Opcode.CPY, Opcode.NOP, Opcode.LAX, Opcode.ANC, Opcode.ALR, Opcode.ARR, Opcode.AXS}
  memoryOperands = {Opcode.LDA, Opcode.LDX, Opcode.LDY, Opcode.STA, Opcode.STX, Opcode.STY, Opcode.AND, Opcode.ORA,
      Opcode.EOR, Opcode.BIT, Opcode.ADC, Opcode.SBC, Opcode.CMP, Opcode.CPX, Opcode.CPY, Opcode.INC, Opcode.DEC,
      Opcode.ASL, Opcode.LSR, Opcode.ROL, Opcode.ROR, Opcode.NOP, Opcode.LAX, Opcode.SAX, Opcode.DCP, Opcode.ISC,
      Opcode.SLO, Opcode.RLA, Opcode.SRE, Opcode.RRA}
  implied = {Opcode.TAX, Opcode.TAY, Opcode.TXA, Opcode.TYA, Opcode.TSX, Opcode.TXS, Opcode.PHA, Opcode.PLA,
      Opcode.PHP, Opcode.PLP, Opcode.INX, Opcode.INY, Opcode.DEX, Opcode.DEY, Opcode.CLC, Opcode.SEC, Opcode.CLI,
      Opcode.SEI, Opcode.CLD, Opcode.SED, Opcode.CLV, Opcode.NOP}
  conditions = {Opcode.BCC: "!c", Opcode.BCS: "c", Opcode.BEQ: "z", Opcode.BNE: "!z", Opcode.BMI: "n",
      Opcode.BPL: "!n", Opcode.BVC: "!v", Opcode.BVS: "v"}.toTable
  allFlags: Flags = {fC, fZ, fN, fV}
  plainOpcodes = {Opcode.LDA, Opcode.LDX, Opcode.LDY, Opcode.STA, Opcode.STX, Opcode.STY, Opcode.SAX, Opcode.TXS,
      Opcode.TAX, Opcode.TAY, Opcode.TXA, Opcode.TYA, Opcode.TSX,
      Opcode.INX, Opcode.INY, Opcode.DEX, Opcode.DEY, Opcode.INC, Opcode.DEC, Opcode.AND, Opcode.ORA, Opcode.EOR,
      Opcode.ASL, Opcode.LSR, Opcode.CMP, Opcode.CPX, Opcode.CPY, Opcode.BIT, Opcode.CLC, Opcode.SEC, Opcode.CLV,
      Opcode.PLA, Opcode.LAX}
    ## The instructions written as plain C when nothing reads the flags they
    ## set (issue 0160).
  commentColumn = 52
  segmentLimit = 0x4000
    ## The most bytes in one segment, as its size is a 16-bit word.

type
  CWriter = object
    subject: Subject
    base: string
      ## The binary's name as a C name, the prefix of the segments and the
      ## dispatcher.
    names: Table[int, string]
      ## The C name of each label, by its address.
    globals: HashSet[string]
      ## The names taken outside the functions.
    defined: HashSet[int]
      ## The labels written as address defines: all but those on the start
      ## of an instruction, which name a function or a goto label.
    refersNames: Table[string, string]
      ## The C name of each name a refers line brings in, by that name.
    hidden: Table[int, Area]
      ## The instructions hidden in a bit's operand (issue 0145).
    code: seq[int]
      ## The addresses of all instructions, the hidden ones too, in order.
    written: HashSet[int]
      ## The addresses instructions write or modify.
    forced: HashSet[int]
      ## The instructions that start a routine whatever their label: the
      ## targets of a jump from another routine, of an address in the data or
      ## the code and of a stack reset.
    addressTaken: HashSet[int]
      ## The instructions an address in the data, an address setup or a
      ## vector points to, which code we don't see may call.
    routineOf: Table[int, int]
      ## The start of the routine each instruction is in, by its address.
    routines: seq[int]
      ## The routine starts, in order.
    members: Table[int, seq[int]]
      ## The instructions of each routine, by its start.
    returnAddresses: Table[int, int]
      ## Where each jsr with inline data returns to, by its address.
    banked: seq[string]
      ## The banked names called, as C names.
    dispatches: HashSet[int]
      ## The rts instructions that return to an address the routine pushed.
    unwinds: Table[int, int]
      ## How many callers a routine may return past, by its start.
    stackResets: HashSet[int]
      ## The txs instructions that set the stack to a constant.
    liveOut: Table[int, Flags]
      ## The flags read after each instruction before they are set again.
    untranslated*: int
    lines: seq[string]
    headers: seq[(string, string)]
      ## The `.h` files that hold the exported files' bytes for a compiler
      ## without oscar64's `#embed` (issue 0164), name and text.

proc cIdentifier(name: string): string =
  ## The name with what C doesn't allow in a name made `_`.
  for character in name:
    result.add(if character in IdentChars: character else: '_')
  if result.len == 0 or result[0] in Digits:
    result = "_" & result

proc unique(name: string, taken: var HashSet[string]): string =
  result = cIdentifier(name)
  while result in keywords or result in taken or result.startsWith("m6502_") or result.startsWith("M6502"):
    result.add "_"
  taken.incl result

proc instructionAt(subject: Subject, address: int): Area =
  ## The instruction that starts at the address, or nil.
  let area = subject.peek(address)
  if area.isInstruction and area.address == address: area else: nil

proc instr(w: CWriter, address: int): Area =
  ## The instruction at the address, a hidden one too, or nil.
  if address < 0 or address >= memorySize: nil
  elif address in w.hidden: w.hidden[address]
  else: w.subject.instructionAt(address)

proc number(value, digits: int): string =
  "0x" & hexDigits(value, digits)

proc uses(opcode: Opcode): Flags =
  ## The flags the instruction reads.
  case opcode
  of Opcode.BCC, Opcode.BCS, Opcode.ADC, Opcode.SBC, Opcode.ROL, Opcode.ROR, Opcode.RLA, Opcode.RRA, Opcode.ISC,
      Opcode.ARR: {fC}
  of Opcode.BEQ, Opcode.BNE: {fZ}
  of Opcode.BMI, Opcode.BPL: {fN}
  of Opcode.BVC, Opcode.BVS: {fV}
  of Opcode.PHP, Opcode.BRK: allFlags
  else: {}

proc defs(opcode: Opcode): Flags =
  ## The flags the instruction sets.
  case opcode
  of Opcode.LDA, Opcode.LDX, Opcode.LDY, Opcode.TAX, Opcode.TAY, Opcode.TXA, Opcode.TYA, Opcode.TSX, Opcode.PLA,
      Opcode.INX, Opcode.INY, Opcode.DEX, Opcode.DEY, Opcode.INC, Opcode.DEC, Opcode.AND, Opcode.ORA, Opcode.EOR,
      Opcode.LAX: {fZ, fN}
  of Opcode.ADC, Opcode.SBC, Opcode.ISC, Opcode.RRA, Opcode.ARR, Opcode.PLP: allFlags
  of Opcode.CMP, Opcode.CPX, Opcode.CPY, Opcode.ASL, Opcode.LSR, Opcode.ROL, Opcode.ROR, Opcode.DCP, Opcode.SLO,
      Opcode.RLA, Opcode.SRE, Opcode.ANC, Opcode.ALR, Opcode.AXS: {fC, fZ, fN}
  of Opcode.BIT: {fZ, fN, fV}
  of Opcode.CLC, Opcode.SEC: {fC}
  of Opcode.CLV: {fV}
  else: {}

proc operandWritten(w: CWriter, area: Area): bool =
  ## True when the code writes the instruction's operand, so the C reads it
  ## at run time (issue 0159).
  w.subject.operandModified(area.address)

proc translatable(w: CWriter, area: Area): bool =
  ## True when the C has the instruction.
  let opcode = area.instruction.opcode
  if area.address in w.written:
    return false
  case area.instruction.addressingMode
  of AddressingMode.Relative: area.address + 1 notin w.written
  of AddressingMode.Immediate: opcode in immediates
  of AddressingMode.Accumulator: true
  of AddressingMode.None: opcode in implied or opcode in {Opcode.RTS, Opcode.RTI}
  of AddressingMode.Absolute: opcode in {Opcode.JSR, Opcode.JMP} or opcode in memoryOperands
  of AddressingMode.Indirect: opcode == Opcode.JMP
  of AddressingMode.Jam: false
  else: opcode in memoryOperands

proc flowOf(w: CWriter, area: Area): Flow =
  let subject = w.subject
  result.call = -1
  result.after = -1
  if not w.translatable(area):
    result.exit = exUnknown
    return
  let opcode = area.instruction.opcode
  let fall = (area.address + area.size) and 0xffff
  case area.instruction.addressingMode
  of AddressingMode.Relative:
    result.next.add(if subject.bankedTarget(area) != -1: -1 else: area.target(subject))
    if not area.alwaysTaken:
      result.next.add fall
  of AddressingMode.Indirect:
    result.exit = exUnknown
  of AddressingMode.Absolute:
    if opcode == Opcode.JMP:
      if w.operandWritten(area):
        result.exit = exUnknown
      else:
        result.next.add(if subject.bankedTarget(area) != -1: -1 else: area.target(subject))
    elif opcode == Opcode.JSR:
      let target = area.target(subject)
      if w.operandWritten(area) or subject.bankedTarget(area) != -1 or w.instr(target) == nil:
        result.callUnknown = true
      else:
        result.call = target
      let routine = subject.routines.getOrDefault(target, nil)
      if routine == nil or not routine.noReturn:
        result.after = w.returnAddresses.getOrDefault(area.address, fall)
    else:
      result.next.add fall
  of AddressingMode.None:
    case opcode
    of Opcode.RTS: result.exit = (if area.address in w.dispatches: exUnknown else: exReturn)
    of Opcode.RTI: result.exit = exNone
    of Opcode.BRK: result.exit = exUnknown
    else: result.next.add fall
  else:
    result.next.add fall

proc nameLabels(w: var CWriter) =
  let subject = w.subject
  for location in subject.memory:
    if location.label != nil and w.instr(location.address) == nil:
      w.names[location.address] = unique(location.labelName, w.globals)
      w.defined.incl location.address
  for name in subject.refersDefines.keys.toSeq.sorted:
    w.refersNames[name] = unique(name, w.globals)
  for location in subject.memory:
    if location.label != nil and location.address notin w.defined:
      w.names[location.address] =
        if location.label.local:
          # Goto labels have a namespace of their own, but not against the
          # defines.
          var name = cIdentifier(location.labelName)
          while name in keywords or name in w.globals or name.startsWith("m6502_"):
            name.add "_"
          name
        else: unique(location.labelName, w.globals)

proc loadsX(w: CWriter, index: int): bool =
  ## True when x holds a constant at the instruction `w.code[index]`: an
  ## `ldx #imm` before it, with only instructions that leave x alone in
  ## between (`ldx #$ff`, `sei`, `txs`), none of them a jump target.
  const writesX = {Opcode.LDX, Opcode.TAX, Opcode.TSX, Opcode.INX, Opcode.DEX, Opcode.LAX, Opcode.AXS, Opcode.PLA,
      Opcode.PLP, Opcode.JSR, Opcode.RTS, Opcode.RTI}
  var k = index
  while k > 0 and w.subject.memory[w.code[k]].label == nil:
    let previous = w.instr(w.code[k - 1])
    if w.code[k - 1] in w.hidden or previous.address + previous.size != w.code[k] or previous.endsFlow or
        previous.instruction.addressingMode == AddressingMode.Relative:
      return false
    let opcode = previous.instruction.opcode
    if opcode == Opcode.LDX:
      return previous.instruction.addressingMode == AddressingMode.Immediate and not w.operandWritten(previous)
    if opcode in writesX:
      return false
    dec k
  false

proc findCode(w: var CWriter) =
  ## The hidden instructions, all instructions, what they write, the
  ## addresses the data and the code point to and the stack resets.
  let subject = w.subject
  for address in subject.hiddenEntries:
    let instruction = instructionByNr[subject.byteAt(address)]
    if subject.instructionAt(address) == nil and instruction.isSome:
      w.hidden[address] = newInstructionArea(address, instruction.get)
  for address in 0 ..< memorySize:
    if w.instr(address) != nil:
      w.code.add address
  for address in w.code:
    let area = w.instr(address)
    if area.instruction.changesTarget:
      let target = area.target(subject)
      if target >= 0:
        w.written.incl target
  var pointers: seq[int]
  for location in subject.memory:
    let area = location.area
    if area == nil or area.address != location.address:
      continue
    if area.kind == akData:
      if not area.isVirtual and area.dataType == dtAddr:
        pointers.add subject.wordAt(area.address)
      elif not area.isVirtual and area.dataType == dtRta:
        pointers.add subject.returnAddressAt(area.address)
    elif area.instruction.opcode == Opcode.JMP and area.instruction.addressingMode == AddressingMode.Indirect:
      let vector = area.target(subject)
      if subject.memory[vector].loaded and subject.memory[(vector + 1) and 0xffff].loaded:
        pointers.add subject.wordAt(vector)
  for built in subject.lowByteSetups.values:
    pointers.add built
  for address in pointers:
    if w.instr(address) != nil:
      w.addressTaken.incl address
      w.forced.incl address
  for index, address in w.code:
    if w.instr(address).instruction.opcode == Opcode.TXS and w.loadsX(index):
      w.stackResets.incl address
      if w.instr(address + 1) != nil:
        w.addressTaken.incl address + 1
        w.forced.incl address + 1
  for returnAddress, call in subject.callsByReturnAddress:
    w.returnAddresses[call] = returnAddress

proc findRoutines(w: var CWriter) =
  ## A routine starts at a label that isn't local, at code no other
  ## instruction falls into, or where `forced` says, and runs up to the next
  ## one, as a 64tass scope.
  let subject = w.subject
  w.routines.setLen 0
  w.routineOf.clear
  var current = -1
  var previousEnd = -1
  for address in w.code:
    let label = subject.memory[address].label
    let continues = address == previousEnd or address in subject.callsByReturnAddress or address in w.hidden
    if current == -1 or address in w.forced or label != nil and not label.local or label == nil and not continues:
      current = address
      w.routines.add address
    w.routineOf[address] = current
    if address notin w.hidden:
      previousEnd = address + w.instr(address).size

proc layout(w: var CWriter) =
  ## Splits the routines until every call, and every jump from another
  ## routine, goes to the start of one (issue 0159), and names them.
  while true:
    w.findRoutines()
    var more: seq[int]
    for address in w.code:
      let flow = w.flowOf(w.instr(address))
      let routine = w.routineOf[address]
      for target in flow.next & @[flow.after]:
        if w.instr(target) != nil and w.routineOf[target] != target and w.routineOf[target] != routine:
          more.add target
      if flow.call != -1 and w.routineOf[flow.call] != flow.call:
        more.add flow.call
    if more.len == 0:
      break
    for target in more:
      w.forced.incl target
  for address in w.code:
    w.members.mgetOrPut(w.routineOf[address], @[]).add address
  var scope = ""
  for start in w.routines:
    let label = w.subject.memory[start].label
    if start notin w.names:
      w.names[start] = unique("routine_" & hexDigits(start, 4), w.globals)
      w.subject.warn(start, "the C starts a routine here, " & w.names[start] & "; name it with a label")
    elif label.local:
      # A local label made a routine of its own needs a name that is unique
      # outside the functions: its 64tass scope's in front.
      w.names[start] = unique(if label.auto: label.name else: scope & label.name, w.globals)
    else:
      scope = w.names[start]

proc findStackUse(w: var CWriter) =
  ## Follows the stack depth through each routine: an rts with an address
  ## pushed returns through it, one below the depth at the start returns
  ## past its caller (`pla pla rts`), and so do the callers of a routine
  ## that returns past more than one.
  for start in w.routines:
    var depth: Table[int, int]
    var stack = @[(start, 0)]
    while stack.len > 0:
      let (address, entry) = stack.pop()
      if address in depth:
        continue
      depth[address] = entry
      let area = w.instr(address)
      var after = entry
      case area.instruction.opcode
      of Opcode.PHA, Opcode.PHP: inc after
      of Opcode.PLA, Opcode.PLP: dec after
      of Opcode.TXS: continue
      of Opcode.RTS:
        if entry >= 2:
          w.dispatches.incl address
        elif entry < 0:
          w.unwinds[start] = max(w.unwinds.getOrDefault(start), (1 - entry) div 2)
      else: discard
      let flow = w.flowOf(area)
      for target in flow.next & @[flow.after]:
        if w.instr(target) != nil and w.routineOf[target] == start and target != start:
          stack.add (target, after)
  var changed = true
  while changed:
    changed = false
    for start in w.routines:
      var levels = w.unwinds.getOrDefault(start)
      for address in w.members[start]:
        let flow = w.flowOf(w.instr(address))
        if flow.call != -1:
          levels = max(levels, w.unwinds.getOrDefault(flow.call) - 1)
        for target in flow.next:
          if w.instr(target) != nil and w.routineOf[target] == target and target != start:
            levels = max(levels, w.unwinds.getOrDefault(target))
      if levels > w.unwinds.getOrDefault(start):
        w.unwinds[start] = levels
        changed = true

proc liveAt(w: CWriter, liveIn, entryLive: Table[int, Flags], routine, address: int): Flags =
  ## The flags read from the address on, seen from the routine.
  if w.instr(address) == nil: allFlags
  elif w.routineOf[address] == routine and address != routine: liveIn.getOrDefault(address)
  elif w.routineOf[address] == address: entryLive.getOrDefault(address)
  else: allFlags

proc findLiveFlags(w: var CWriter) =
  ## The flags read after each instruction (issue 0160), over all routines:
  ## at a jsr what the routine reads, at its rts what its callers read after
  ## the call. A routine code we don't see may enter returns them all.
  var entryLive, exitLive, liveIn: Table[int, Flags]
  var known: HashSet[int]
  for address in w.code:
    let flow = w.flowOf(w.instr(address))
    if flow.call != -1:
      known.incl flow.call
    for target in flow.next:
      if w.instr(target) != nil and w.routineOf[target] == target and w.routineOf[address] != target:
        known.incl target
  for start in w.routines:
    if start notin known or start in w.addressTaken:
      exitLive[start] = allFlags
  var changed = true
  while changed:
    changed = false
    for start in w.routines:
      let members = w.members[start]
      var local = true
      while local:
        local = false
        for k in countdown(members.high, 0):
          let address = members[k]
          let area = w.instr(address)
          let flow = w.flowOf(area)
          var output: Flags
          case flow.exit
          of exUnknown: output = allFlags
          of exReturn: output = exitLive.getOrDefault(start)
          of exNone: discard
          for target in flow.next:
            output = output + w.liveAt(liveIn, entryLive, start, target)
          var input: Flags
          if flow.exit == exUnknown or flow.callUnknown:
            output = allFlags
            input = allFlags
          elif flow.call != -1:
            if flow.after != -1:
              output = w.liveAt(liveIn, entryLive, start, flow.after)
            if w.unwinds.getOrDefault(flow.call) > 0:
              output = output + exitLive.getOrDefault(start)
            input = entryLive.getOrDefault(flow.call)
          else:
            input = uses(area.instruction.opcode) + (output - defs(area.instruction.opcode))
          if address notin w.liveOut or output != w.liveOut[address]:
            w.liveOut[address] = output
            local = true
          if address notin liveIn or input != liveIn[address]:
            liveIn[address] = input
            local = true
      let entry = liveIn.getOrDefault(start)
      if entry != entryLive.getOrDefault(start):
        entryLive[start] = entry
        changed = true
      for address in members:
        let flow = w.flowOf(w.instr(address))
        var exits: seq[(int, Flags)]
        if flow.call != -1:
          exits.add (flow.call, w.liveOut[address])
        for target in flow.next:
          if w.instr(target) != nil and w.routineOf[target] == target and target != start:
            exits.add (target, exitLive.getOrDefault(start))
        for (routine, flags) in exits:
          let exit = exitLive.getOrDefault(routine) + flags
          if exit != exitLive.getOrDefault(routine):
            exitLive[routine] = exit
            changed = true

proc valueName(w: CWriter, address, digits: int): string =
  ## An address as the C names it: a define, a define plus the offset, or a
  ## number.
  if address in w.defined:
    return w.names[address]
  let area = w.subject.peek(address)
  if area != nil:
    let labelAddress = area.labelAddressFor(address, w.subject)
    if labelAddress != -1 and labelAddress in w.defined:
      return w.names[labelAddress] & " + " & number(address - labelAddress, 1)
  number(address, digits)

proc refersName(w: CWriter, area: Area): string =
  ## The C name of the operand a refers line names, plus or minus the
  ## distance to the value, or empty when it has no define in the C.
  let subject = w.subject
  if area.address notin subject.refersLabels:
    return ""
  let name = subject.refersNames[area.address]
  let labelAddress = subject.refersLabels[area.address]
  result = if name in w.refersNames: w.refersNames[name]
           elif labelAddress in w.defined and subject.memory[labelAddress].labelName == name: w.names[labelAddress]
           else: return ""
  if area.instruction.addressingMode == AddressingMode.Immediate:
    return
  let value = area.target(subject)
  if value > labelAddress:
    result.add " + " & number(value - labelAddress, 1)
  elif value < labelAddress:
    result.add " - " & number(labelAddress - value, 1)

proc immediate(w: CWriter, area: Area): string =
  let subject = w.subject
  if w.operandWritten(area):
    return "MEM(" & number(area.address + 1, 4) & ")"
  let value = subject.byteAt(area.address + 1)
  let isLow = area.address in subject.lowByteSetups
  if isLow or area.address in subject.highByteSetups:
    var name = w.refersName(area)
    if name.len == 0:
      let built = if isLow: subject.lowByteSetups[area.address] else: subject.highByteSetups[area.address]
      name = w.valueName(built, 4)
    if not name.startsWith("0x"):
      return (if isLow: "(m6502_byte)(" & name & ")" else: "(m6502_byte)((" & name & ") >> 8)")
  number(value, 2)

proc memoryOperand(w: CWriter, area: Area): string =
  ## The address a memory operand names, as a C expression: read from the
  ## code at run time when the code writes it (issue 0159).
  let mode = area.instruction.addressingMode
  let zeroPage = mode in {AddressingMode.ZeroPage, AddressingMode.ZeroPageX, AddressingMode.ZeroPageY,
      AddressingMode.IndX, AddressingMode.IndY}
  var name = ""
  if w.operandWritten(area):
    name = if zeroPage: "MEM(" & number(area.address + 1, 4) & ")"
           else: "m6502_word_at(" & number(area.address + 1, 4) & ")"
  else:
    name = w.refersName(area)
    if name.len == 0:
      name = w.valueName(area.target(w.subject), if zeroPage: 2 else: 4)
  case mode
  of AddressingMode.ZeroPageX: "ZPX(" & name & ")"
  of AddressingMode.ZeroPageY: "ZPY(" & name & ")"
  of AddressingMode.AbsoluteX: name & " + x"
  of AddressingMode.AbsoluteY: name & " + y"
  of AddressingMode.IndX: "INDX(" & name & ")"
  of AddressingMode.IndY: "INDY(" & name & ")"
  else: name

proc asmText(area: Area, subject: Subject): string =
  (toLowerAscii($area.instruction.opcode) & " " & operandText(area, subject)).strip

proc untranslated(w: var CWriter, address: int, area: Area): string =
  inc w.untranslated
  "UNTRANSLATED(" & number(address, 4) & ", \"" & asmText(area, w.subject).replace("\\", "\\\\").replace("\"",
      "\\\"") & "\");"

proc gotoName(w: CWriter, address: int): string =
  ## The goto label of an instruction: the start of a routine has one of its
  ## own, as oscar64 doesn't take a label with the function's name, and an
  ## instruction without a label gets one from its address.
  if w.routineOf[address] == address: "m6502_start"
  elif address in w.names: w.names[address]
  else: "m6502_" & hexDigits(address, 4)

proc loopHook(w: CWriter, area: Area, target: int): string =
  ## The port's hook before a jump back (issue 0161), with the cycles of the
  ## instructions from the target up to the jump. A jump to another routine
  ## counts only its own cycles: the code in between isn't a loop body
  ## (issue 0167).
  if target > area.address:
    return ""
  var cycles = 0
  if w.routineOf[target] != w.routineOf[area.address]:
    cycles = area.instruction.cycles
  else:
    for address in w.code[w.code.lowerBound(target) .. w.code.lowerBound(area.address)]:
      if address notin w.hidden:
        cycles += w.instr(address).instruction.cycles
  if area.instruction.addressingMode == AddressingMode.Relative:
    inc cycles
  "M6502_LOOP(" & number(area.address, 4) & ", " & $cycles & "); "

proc call(w: CWriter, area: Area, target: int): string =
  ## A jsr to the start of a routine, with a return after it when the
  ## routine returned past this one (issue 0159).
  let call = "jsr(" & number(area.address + 2, 4) & "); " & w.names[target] & "();"
  if w.unwinds.getOrDefault(target) > 0: "{ m6502_byte m6502_s = sp; " & call & " if (sp != m6502_s) return; }"
  else: call

proc transfer(w: var CWriter, area: Area, target: int, call: bool, gotos: var HashSet[int]): string =
  ## A jsr (`call`), or a jmp, branch or fall-through, to the target from
  ## the instruction in `area`: a call, a goto inside the routine, or a call
  ## and a return for another routine.
  let subject = w.subject
  if subject.bankedTarget(area) == target and target != -1 and (area.address + area.size != target or call):
    let name = cIdentifier(subject.memory[target].banked.name)
    if name notin w.banked:
      w.banked.add name
    return name & "();" & (if call: "" else: " return;")
  let current = w.routineOf[area.address]
  let instruction = w.instr(target)
  if instruction != nil and not call and w.routineOf[target] == current and
      (target != current or area.instruction.opcode != Opcode.JSR):
    gotos.incl target
    return w.loopHook(area, target) & "goto " & w.gotoName(target) & ";"
  if instruction != nil and w.routineOf[target] == target:
    return (if call: w.call(area, target) else: w.loopHook(area, target) & w.names[target] & "(); return;")
  if not subject.memory[target].loaded:
    return (if call: "m6502_call(" & number(target, 4) & ");"
            else: "m6502_call(" & number(target, 4) & "); return;")
  w.untranslated(area.address, area)

proc plain(w: CWriter, area: Area, operand: string): string =
  ## The instruction as plain C, without its flags (issue 0160); `operand`
  ## is its address, or its value for an immediate. Empty for one that does
  ## nothing but set flags.
  let opcode = area.instruction.opcode
  let mode = area.instruction.addressingMode
  let value = if mode == AddressingMode.Immediate: operand
              elif operand.len == 0: ""
              else: "MEM(" & operand & ")"
  case opcode
  of Opcode.LDA: "a = " & value & ";"
  of Opcode.LDX: "x = " & value & ";"
  of Opcode.LDY: "y = " & value & ";"
  of Opcode.LAX: "a = x = " & value & ";"
  of Opcode.STA: value & " = a;"
  of Opcode.STX: value & " = x;"
  of Opcode.STY: value & " = y;"
  of Opcode.SAX: value & " = a & x;"
  of Opcode.TXS: "sp = x;"
  of Opcode.TAX: "x = a;"
  of Opcode.TAY: "y = a;"
  of Opcode.TXA: "a = x;"
  of Opcode.TYA: "a = y;"
  of Opcode.TSX: "x = sp;"
  of Opcode.INX: "x++;"
  of Opcode.INY: "y++;"
  of Opcode.DEX: "x--;"
  of Opcode.DEY: "y--;"
  of Opcode.INC: value & "++;"
  of Opcode.DEC: value & "--;"
  of Opcode.AND: "a &= " & value & ";"
  of Opcode.ORA: "a |= " & value & ";"
  of Opcode.EOR: "a ^= " & value & ";"
  of Opcode.ASL: (if value.len == 0: "a <<= 1;" else: value & " <<= 1;")
  of Opcode.LSR: (if value.len == 0: "a >>= 1;" else: value & " >>= 1;")
  of Opcode.PLA: "a = m6502_pull();"
  of Opcode.CMP, Opcode.CPX, Opcode.CPY, Opcode.BIT:
    # The read stays, as it may be I/O.
    (if mode == AddressingMode.Immediate: "" else: "(void)" & value & ";")
  else: ""

proc instructionText(w: var CWriter, area: Area, operand, full: string): string =
  ## The macro call, or the plain C when nothing reads the flags it sets.
  let opcode = area.instruction.opcode
  if opcode in plainOpcodes and defs(opcode) * w.liveOut.getOrDefault(area.address, allFlags) == {}:
    w.plain(area, operand)
  else: full

proc statements(w: var CWriter, area: Area, next: int, gotos: var HashSet[int]): seq[string] =
  ## The C of the instruction in `area`, then what makes the flow go on to
  ## the instruction after it, when that isn't `next`.
  let subject = w.subject
  let instruction = area.instruction
  let opcode = instruction.opcode
  let name = toLowerAscii($opcode)
  let mode = instruction.addressingMode
  var fallsTo = area.address + area.size
  var statement = ""
  if not w.translatable(area):
    statement = w.untranslated(area.address, area)
  else:
    case mode
    of AddressingMode.Relative:
      let target = area.target(subject)
      let transfer = w.transfer(area, target, false, gotos)
      statement = "if (" & conditions[opcode] & ") " &
          (if transfer.count(';') > 1: "{ " & transfer & " }" else: transfer)
    of AddressingMode.Immediate:
      let value = w.immediate(area)
      statement = w.instructionText(area, value, name & "_imm(" & value & ");")
    of AddressingMode.Accumulator:
      statement = w.instructionText(area, "", name & "_a();")
    of AddressingMode.None:
      statement =
        case opcode
        of Opcode.RTS:
          if area.address in w.dispatches: w.base & "_goto((m6502_word)(m6502_pull_address() + 1)); return;"
          else: "rts();"
        of Opcode.RTI: "rti();"
        else: w.instructionText(area, "", name & "();")
      if area.address in w.stackResets and fallsTo in w.addressTaken:
        statement.add " M6502_RESET_STACK(" & number(fallsTo, 4) & ");"
    of AddressingMode.Absolute:
      if opcode == Opcode.JSR:
        statement =
          if w.operandWritten(area):
            "jsr(" & number(area.address + 2, 4) & "); " & w.base & "_goto(m6502_word_at(" &
                number(area.address + 1, 4) & "));"
          else: w.transfer(area, area.target(subject), true, gotos)
        fallsTo = w.flowOf(area).after
      elif opcode == Opcode.JMP:
        statement =
          if w.operandWritten(area): w.base & "_goto(m6502_word_at(" & number(area.address + 1, 4) & ")); return;"
          else: w.transfer(area, area.target(subject), false, gotos)
      else:
        let operand = w.memoryOperand(area)
        statement = w.instructionText(area, operand, name & "_mem(" & operand & ");")
    of AddressingMode.Indirect:
      let pointer = if w.operandWritten(area): "m6502_word_at(" & number(area.address + 1, 4) & ")"
                    else: w.valueName(area.target(subject), 4)
      statement = w.base & "_goto(m6502_vector(" & pointer & ")); return;"
      fallsTo = -1
    else:
      let operand = w.memoryOperand(area)
      statement = w.instructionText(area, operand, name & "_mem(" & operand & ");")
  let comment = "// " & asmText(area, subject)
  let indent = if statement.len == 0: 0 else: max(1, commentColumn - 4 - statement.len)
  result.add statement & repeat(' ', indent) & comment
  if area.endsFlow or opcode == Opcode.BRK or fallsTo == -1 or fallsTo == next:
    return
  fallsTo = fallsTo and 0xffff
  if w.instr(fallsTo) != nil:
    if w.routineOf[fallsTo] == w.routineOf[area.address]:
      gotos.incl fallsTo
      result.add "goto " & w.gotoName(fallsTo) & ";"
    else:
      result.add w.names[fallsTo] & "(); return;"
  else:
    inc w.untranslated
    result.add "UNTRANSLATED(" & number(fallsTo, 4) & ", \"runs into memory that isn't code\");"

proc add(w: var CWriter, line: string) =
  w.lines.add line

proc addComment(w: var CWriter, location: MemoryLocation, indent: string) =
  for line in location.comment:
    w.add (indent & "// " & line).strip(leading = false)

proc writeRoutine(w: var CWriter, start: int) =
  let subject = w.subject
  let addresses = w.members[start]
  var gotos: HashSet[int]
  var bodies: seq[seq[string]]
  for k, address in addresses:
    let next = if k + 1 < addresses.len: addresses[k + 1] else: -1
    bodies.add w.statements(w.instr(address), next, gotos)
  w.add ""
  w.addComment(subject.memory[start], "")
  w.add "void " & w.names[start] & "(void) {"
  for k, address in addresses:
    if k > 0:
      w.addComment(subject.memory[address], "    ")
    if address in gotos:
      w.add w.gotoName(address) & ":"
    for statement in bodies[k]:
      w.add "    " & statement
  w.add "}"

proc writeDispatcher(w: var CWriter) =
  ## The function a jump to a computed address goes through (issue 0159).
  w.add ""
  w.add "// A jmp or rts to a computed address: the routine there."
  w.add "void " & w.base & "_goto(m6502_word address) {"
  w.add "    switch (address) {"
  for start in w.routines:
    w.add "    case " & number(start, 4) & ": " & w.names[start] & "(); return;"
  w.add "    }"
  w.add "    m6502_untranslated(address, \"a jump to an address without a routine\");"
  w.add "}"

proc headerName(subject: Subject, region: ExportRegion, part, parts: int): string =
  ## The name of the `.h` file that holds (part of) an exported file's bytes:
  ## `charset.bin` gives `charset.h`, unless another export has that stem.
  let (_, stem, extension) = splitFile(region.fileName)
  result = stem
  if subject.exports.anyIt(it != region and splitFile(it.fileName).name == stem):
    result.add "_" & extension[1 .. ^1]
  if parts > 1:
    result.add "_" & $part
  result.add ".h"

proc writeImage(w: var CWriter) =
  ## The loaded memory that isn't virtual, as arrays and a table of them. An
  ## exported region is a segment of its own, read from its file (issue 0164).
  let subject = w.subject
  let base = w.base
  var exportAt: Table[int, ExportRegion]
  for region in subject.exports:
    if not subject.isVirtualAt(region.start):
      exportAt[region.start] = region
  var segments: seq[(int, int)]
  var parts: Table[int, (ExportRegion, int, int)]
    ## The export segments by start: the region, the part and the parts.
  var address = 0
  while address < memorySize:
    if address in exportAt:
      let region = exportAt[address]
      let count = (region.finish - region.start + segmentLimit - 1) div segmentLimit
      for part in 0 ..< count:
        let start = region.start + part * segmentLimit
        segments.add (start, min(region.finish, start + segmentLimit))
        parts[start] = (region, part + 1, count)
      address = region.finish
    elif subject.memory[address].loaded and not subject.isVirtualAt(address):
      let start = address
      while address < memorySize and address - start < segmentLimit and subject.memory[address].loaded and
          not subject.isVirtualAt(address) and (address == start or address notin exportAt):
        inc address
      segments.add (start, address)
    else:
      inc address
  for (start, finish) in segments:
    w.add ""
    let declaration = "static const m6502_byte " & base & "_" & hexDigits(start, 4) & "[] = {"
    if start in parts:
      let (region, part, count) = parts[start]
      let label = subject.memory[start].labelName
      let header = subject.headerName(region, part, count)
      w.add declaration & repeat(' ', max(1, commentColumn - declaration.len)) & "// $" & hexDigits(start, 4) &
          (if label.len > 0: " " & label else: "") & ", " & region.fileName
      w.add "#ifdef __OSCAR64C__"
      w.add "#embed " & $(finish - start) & " " & $(region.headerSize + start - region.start) & " \"" &
          region.fileName & "\""
      w.add "#else"
      w.add "#include \"" & header & "\""
      w.add "#endif"
      w.add "};"
      var text = "// " & region.fileName & (if count > 1: ", part " & $part & " of " & $count else: "") &
          ", for a compiler without oscar64's #embed.\n"
      for lineStart in countup(start, finish - 1, 16):
        let lineEnd = min(finish, lineStart + 16)
        var line = ""
        for a in lineStart ..< lineEnd:
          line.add number(subject.memory[a].data, 2) & ","
          if a + 1 < lineEnd:
            line.add " "
        text.add line & "\n"
      w.headers.add (header, text)
      continue
    w.add declaration
    var line = ""
    var lineStart = start
    proc flush(w: var CWriter) =
      if line.len > 0:
        let label = subject.memory[lineStart].labelName
        let comment = "// $" & hexDigits(lineStart, 4) & (if label.len > 0: " " & label else: "")
        w.add "    " & line & repeat(' ', max(1, commentColumn - 4 - line.len)) & comment
        line = ""
    for address in start ..< finish:
      if line.len > 0 and (address - lineStart >= 8 or subject.memory[address].label != nil):
        w.flush()
      if line.len == 0:
        lineStart = address
      line.add number(subject.memory[address].data, 2) & ","
      if address - lineStart < 7:
        line.add " "
    w.flush()
    w.add "};"
  w.add ""
  w.add "const M6502Segment " & base & "_segments[] = {"
  for (start, finish) in segments:
    w.add "    {" & number(start, 4) & ", " & $(finish - start) & ", " & base & "_" & hexDigits(start, 4) & "},"
  w.add "};"
  w.add "const unsigned " & base & "_segment_count = " & $segments.len & ";"

proc writeC*(subject: Subject, flowerName: string): (string, int, seq[(string, string)]) =
  ## The subject as C, the number of statements left untranslated, and the
  ## `.h` files for the exported files (issue 0164), name and text.
  var w = CWriter(subject: subject)
  w.base = cIdentifier(subject.outputFileName.dup(removeSuffix(".asm")))
  for name in ["_goto", "_segments", "_segment_count"]:
    w.globals.incl w.base & name
  w.findCode()
  w.nameLabels()
  w.layout()
  w.findStackUse()
  w.findLiveFlags()
  var routines: seq[string]
  for start in w.routines:
    let before = w.lines.len
    w.writeRoutine(start)
    routines.add w.lines[before .. ^1].join("\n")
  w.lines = @[]
  if w.routines.len > 0:
    w.writeDispatcher()
  w.writeImage()
  let image = w.lines.join("\n")
  w.lines = @[]
  w.add "// " & subject.outputFileName.dup(removeSuffix(".asm")) & ".c, written by Deflower from " & flowerName &
      " (issue 0158)."
  w.add "// The instructions are m6502.h's, or plain C where nothing reads the flags"
  w.add "// they set; the original after each one."
  w.add ""
  w.add "#include \"m6502.h\""
  var defines: seq[(string, string)]
  for address in w.defined.toSeq.sorted:
    defines.add (w.names[address], number(address, 4))
  for name, address in subject.refersDefines:
    defines.add (w.refersNames[name], number(address, 4))
  if defines.len > 0:
    w.add ""
    for (name, value) in defines:
      w.add "#define " & name & " " & value
  if w.routines.len > 0 or w.banked.len > 0:
    w.add ""
    for name in w.banked.sorted:
      w.add "void " & name & "(void);"
    for start in w.routines:
      w.add "void " & w.names[start] & "(void);"
    if w.routines.len > 0:
      w.add "void " & w.base & "_goto(m6502_word address);"
  var text = w.lines.join("\n") & "\n"
  for routine in routines:
    text.add routine & "\n"
  text.add image & "\n"
  (text, w.untranslated, w.headers)
