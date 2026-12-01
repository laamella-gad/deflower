## Writes <flo name>_out/<binary>.map: what covers each part of memory, one line per
## code run, array and gap (issue 0075).

import std/[algorithm, strutils, tables]
import mpu6502
import printing, subject

proc isGap*(location: MemoryLocation): bool =
  ## Loaded memory that no area covers. An included virtual area dropped
  ## as unused still covers its memory.
  location.loaded and location.area == nil and not location.droppedVirtual

proc range*(start, finish: int): string =
  "$" & hexDigits(start, 4) & "-$" & hexDigits(finish, 4)

proc startsRoutine(location: MemoryLocation): bool =
  location.label != nil and not location.label.local

proc describe(area: Area, count: int): string =
  let typeName = if area.dataType == dtUnknown: "untyped" else: $area.dataType
  (if area.isVirtual: " virtual " else: " ") & typeName &
    (if count > 1: "[" & $count & "]" else: "") &
    (if area.exported != nil: " export " & area.exported.fileName else: "")

proc label(name: string): string =
  if name.len > 0: " " & name else: ""

proc instructionBefore(subject: Subject, address: int): Area =
  ## The decoded instruction that ends right before `address`, or nil.
  for size in 1 .. 3:
    if address - size >= 0:
      let area = subject.memory[address - size].area
      if area.isInstruction and area.address == address - size and area.size == size:
        return area

proc loopStart(subject: Subject, loop: int, register: char): int =
  ## The constant the index register is loaded with before the loop at
  ## `loop`, a few instructions back, or -1.
  const writesX = {Opcode.LDX, Opcode.TAX, Opcode.TSX, Opcode.INX, Opcode.DEX, Opcode.LAX}
  const writesY = {Opcode.LDY, Opcode.TAY, Opcode.INY, Opcode.DEY}
  var address = loop
  for _ in 0 ..< 4:
    let area = subject.instructionBefore(address)
    if area == nil or area.endsFlow:
      return -1
    let instruction = area.instruction
    if instruction.addressingMode == AddressingMode.Immediate and
        instruction.opcode == (if register == 'x': Opcode.LDX else: Opcode.LDY):
      return subject.byteAt(area.address + 1)
    if instruction.opcode in (if register == 'x': writesX else: writesY):
      return -1
    address = area.address
  -1

proc loopArrays(subject: Subject): seq[(int, string)] =
  ## The arrays the loops index (issue 0113): a loop counting x or y up from
  ## a constant to a `cpx`/`cpy` constant, or down from a constant to 0, and
  ## an absolute or zero-page access indexed with it inside. Suggestions
  ## only, by start: a range inside one array already is left out, unless
  ## that is an untouched_/unused_ range of the skeleton's.
  var found: OrderedTable[(int, int), seq[string]]
  for location in subject.memory:
    let branch = location.area
    if not branch.isInstruction or branch.address != location.address or
        branch.instruction.opcode notin {Opcode.BNE, Opcode.BCC, Opcode.BPL}:
      continue
    let loop = branch.target(subject)
    if loop >= branch.address:
      continue
    let step = subject.instructionBefore(branch.address)
    if step == nil:
      continue
    var register: char
    var first, last: int
    let opcode = step.instruction.opcode
    if opcode in {Opcode.CPX, Opcode.CPY} and step.instruction.addressingMode == AddressingMode.Immediate and
        branch.instruction.opcode in {Opcode.BNE, Opcode.BCC}:
      register = if opcode == Opcode.CPX: 'x' else: 'y'
      let counter = subject.instructionBefore(step.address)
      if counter == nil or counter.instruction.opcode != (if register == 'x': Opcode.INX else: Opcode.INY):
        continue
      first = subject.loopStart(loop, register)
      last = subject.byteAt(step.address + 1) - 1
    elif opcode in {Opcode.DEX, Opcode.DEY} and branch.instruction.opcode in {Opcode.BNE, Opcode.BPL}:
      register = if opcode == Opcode.DEX: 'x' else: 'y'
      last = subject.loopStart(loop, register)
      if last < 0:
        continue
      if branch.instruction.opcode == Opcode.BPL:
        first = 0
        if last >= 0x80:
          continue
      else:
        first = 1
        if last == 0:
          last = 0xff
          first = 0
    else:
      continue
    if first < 0 or last < first:
      continue
    let modes = if register == 'x': {AddressingMode.AbsoluteX, AddressingMode.ZeroPageX}
        else: {AddressingMode.AbsoluteY, AddressingMode.ZeroPageY}
    var address = loop
    while address < branch.address:
      let area = subject.memory[address].area
      if not area.isInstruction or area.address != address:
        break
      if area.instruction.addressingMode in modes and area.instruction.opcode notin {Opcode.JMP, Opcode.JSR}:
        let base = area.target(subject)
        let key = (base + first, base + last + 1)
        if key[1] <= memorySize:
          found.mgetOrPut(key, @[]).add "$" & hexDigits(area.address, 4) & " with " & register & " $" &
              hexDigits(first, 2) & "-$" & hexDigits(last, 2)
      address += area.size
  for key, by in found:
    let (start, finish) = key
    let area = subject.peek(start)
    if area.isData and not area.isSkeletonRange and subject.endOfArray(area) >= finish:
      continue
    result.add (start, range(start, finish) & " indexed by " & by.join(", ") & ", " & $(finish - start) &
        (if finish - start == 1: " byte" else: " bytes"))

proc mapLines*(subject: Subject): seq[string] =
  ## The lines in address order; a zero-page pointer (issue 0107) and an
  ## array a loop indexes (issue 0113) before what covers their memory.
  var extra: seq[(int, string)]
  for pointer in subject.zeroPagePointers:
    extra.add (pointer, range(pointer, pointer + 2) & " pointer" & label(subject.memory[pointer].labelName))
  extra.add subject.loopArrays()
  extra.sort(proc (a, b: (int, string)): int = cmp(a[0], b[0]))
  let memory = subject.memory
  var address = 0
  while address < memorySize:
    let area = memory[address].area
    let start = address
    if area.isInstruction:
      address = area.address + area.size
      while address < memorySize and memory[address].area.isInstruction and
          memory[address].area.address == address and not startsRoutine(memory[address]):
        address += memory[address].area.size
      result.add range(start, address) & " code" & label(memory[start].labelName)
    elif area.isData:
      let first = area
      var last = first
      var count = 1
      address = first.address + first.size
      while address < memorySize and memory[address].area.isData and
          memory[address].area.address == address and
          last.isInSameArray(memory[address].area, last.indexInArray + 1) and
          memory[address].area.isVirtual == first.isVirtual and
          memory[address].area.exported == first.exported:
        last = memory[address].area
        inc count
        address += last.size
      result.add range(first.address, address) & describe(first, count) & label(first.labelFor(first.address, subject))
    else:
      let gap = isGap(memory[start])
      while address < memorySize and memory[address].area == nil and isGap(memory[address]) == gap:
        inc address
      if gap:
        result.add range(start, address) & " gap"
  var i = 0
  for (start, line) in extra:
    while i < result.len and parseHexInt(result[i][1 .. 4]) < start:
      inc i
    result.insert(line, i)
    inc i

proc gaps*(subject: Subject): seq[(int, int)] =
  ## The gaps: loaded memory no area covers, as (start, end) with the end
  ## exclusive.
  var address = 0
  while address < memorySize:
    if isGap(subject.memory[address]):
      let start = address
      while address < memorySize and isGap(subject.memory[address]):
        inc address
      result.add (start, address)
    else:
      inc address

proc viceLabels*(subject: Subject): seq[string] =
  ## The lines of <binary>.vs, a VICE monitor label file (`ll`, issue 0177):
  ## the labels from the .flo files that the output prints, and the banked
  ## names it uses, in address order. Auto labels and `_` locals, which
  ## repeat from routine to routine, are left out.
  for address in 0 ..< memorySize:
    let location = subject.memory[address]
    if subject.isPrintedBanked(address):
      result.add "al C:" & hexDigits(address, 4).toLowerAscii & " ." & location.banked.name
    let label = location.label
    if label != nil and not label.auto and not label.local:
      result.add "al C:" & hexDigits(address, 4).toLowerAscii & " ." & label.name
