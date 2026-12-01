## Passes over the decoded code, after the flow analysis: the zero-page
## pointers (issue 0107), the address setups (issue 0074), the refers lines
## (issue 0152) and the auto labels on self-modified operands (issue 0106).

import std/[algorithm, sets, tables]
import mpu6502
import printing, subject, operands

proc isAddressVariable(subject: Subject, address: int): bool =
  ## True when an addr element starts at `address`, or a zero-page pointer
  ## (issue 0107): the only memory an address setup stores to, since two
  ## adjacent bytes, even a word, can just as well hold two colors, two
  ## characters or a number.
  let area = subject.peek(address)
  (area.isData and area.address == address and area.dataType == dtAddr) or address in subject.facts.zeroPagePointers

proc findZeroPagePointers*(subject: Subject) =
  ## The zero-page pairs an instruction uses as a pointer, through `(zp),
  ## y` or `(zp, x)`, unless a .flo line of the file's own declares either
  ## byte (an addr is one already; a word or a byte says it isn't).
  var used: array[0x100, bool]
  for location in subject.memory:
    let area = location.area
    if area.isInstruction and area.address == location.address and
        area.instruction.addressingMode in {AddressingMode.IndY, AddressingMode.IndX}:
      used[subject.image.byteAt(area.address + 1)] = true
  for pointer in 0 ..< 0xff:
    if used[pointer]:
      let low = subject.memory[pointer].area
      let high = subject.memory[pointer + 1].area
      if not low.isOwnData and not high.isOwnData:
        subject.facts.zeroPagePointers.add pointer

proc storedImmediate(subject: Subject, load, store: int): int =
  ## Where the store at `store` puts the value the immediate load at `load`
  ## gave its register, or -1 when they aren't such a pair.
  let loadInstruction = subject.memory[load].area.instruction
  let storeInstruction = subject.memory[store].area.instruction
  if loadInstruction.addressingMode != AddressingMode.Immediate:
    return -1
  let matchingStore = case loadInstruction.opcode
    of Opcode.LDA: Opcode.STA
    of Opcode.LDX: Opcode.STX
    of Opcode.LDY: Opcode.STY
    else: return -1
  if storeInstruction.opcode != matchingStore:
    return -1
  case storeInstruction.addressingMode
  of AddressingMode.ZeroPage: subject.image.byteAt(store + 1)
  of AddressingMode.Absolute: word(subject.image.byteAt(store + 1), subject.image.byteAt(store + 2))
  else: -1

proc findAddressSetups*(subject: Subject) =
  ## Finds the code that stores the two halves of a constant address (issue
  ## 0074): four instructions in a row, each half an immediate load and a
  ## store of the same register, the halves in either order, stored to the
  ## two bytes of an addr. A label on the second, third or fourth
  ## instruction ends the match, since the code can be entered there, and
  ## an instruction is part of one match at most. The built address is
  ## labelled like a data reference, and the writer prints the immediates
  ## as `#<label` and `#>label` (issue 0034). All matches are found before
  ## any label is added, so a new label doesn't end another match. Run
  ## after `findZeroPagePointers`.
  var address = 0
  while address < memorySize:
    var starts: array[4, int]
    var next = address
    var i = 0
    while i < 4 and next < memorySize:
      let area = subject.memory[next].area
      if not area.isInstruction or area.address != next or (i > 0 and subject.memory[next].label != nil):
        break
      starts[i] = next
      next += area.size
      inc i
    block match:
      if i < 4:
        break match
      let store1 = subject.storedImmediate(starts[0], starts[1])
      let store2 = subject.storedImmediate(starts[2], starts[3])
      if store1 == -1 or store2 == -1:
        break match
      if not subject.isAddressVariable(min(store1, store2)):
        break match
      var low, high: int
      if store2 == store1 + 1:
        low = starts[0]
        high = starts[2]
      elif store1 == store2 + 1:
        low = starts[2]
        high = starts[0]
      else:
        break match
      let built = word(subject.image.byteAt(low + 1), subject.image.byteAt(high + 1))
      subject.facts.lowByteSetups[low] = built
      subject.facts.highByteSetups[high] = built
      # The loop's own increment then lands on the next instruction.
      address = next - 1
    inc address
  for low, built in subject.facts.lowByteSetups:
    if subject.peek(built) == nil and subject.image.loaded[built] and subject.memory[built].label == nil:
      # A built address is a strong sign, so even a gap gets a name
      # (issue 0107), printed as a define there.
      subject.ensureLabelled(built, "d", low)
    else:
      subject.labelDataReference(built, low)

proc labelsByName(subject: Subject): Table[string, int] =
  ## The address of each .flo label and banked name.
  for location in subject.memory:
    if location.banked != nil and location.banked.name notin result:
      result[location.banked.name] = location.address
    if location.label != nil and not location.label.auto and location.label.name notin result:
      result[location.label.name] = location.address

proc setupPartner(subject: Subject, address: int): int =
  ## The other immediate of the address setup whose low or high byte the
  ## immediate at `address` loads, or -1.
  let isLow = address in subject.facts.lowByteSetups
  if not isLow and address notin subject.facts.highByteSetups:
    return -1
  let built = if isLow: subject.facts.lowByteSetups[address] else: subject.facts.highByteSetups[address]
  let others = if isLow: subject.facts.highByteSetups else: subject.facts.lowByteSetups
  # The four instructions of a setup take at most 10 bytes.
  for other in address - 10 .. address + 10:
    if other in others and others[other] == built:
      return other
  -1

proc resolveRefersNames*(subject: Subject) =
  ## Finds what each refers line (issue 0152) names, into `Facts.refers`: a
  ## label or banked name, or else a name of its own for the operand's
  ## address, into `refersDefines`. On an address setup's immediate the
  ## name goes on both its immediates. On self-modifying code (issue 0106)
  ## it must be a label. A line on anything else is an error. Run after the
  ## address setups, with `operandWriters` known.
  let addressByName = subject.labelsByName()
  var addresses: seq[int]
  for address in subject.refersNames.keys:
    addresses.add address
  addresses.sort()
  for address in addresses:
    # The partner of an address setup half resolved before has its name.
    let name = if address in subject.facts.refers: subject.facts.refers[address].name
               else: subject.refersNames[address]
    let area = subject.memory[address].area
    let place = "Refers line at " & asHexWord(address)
    if not area.isInstruction or area.address != address:
      subject.diagnostics.errors.add place & ": no instruction there"
      continue
    let partner = subject.setupPartner(address)
    var value = -1
    if partner != -1:
      value = if address in subject.facts.lowByteSetups: subject.facts.lowByteSetups[address]
          else: subject.facts.highByteSetups[address]
    elif area.instruction.addressingMode != AddressingMode.Relative:
      value = area.target(subject)
    if value == -1:
      subject.diagnostics.errors.add place & ": no instruction with an address operand or address setup there"
      continue
    let modified = partner == -1 and subject.facts.operandModified(address)
    if modified and name notin addressByName:
      # The operand is only what the image holds when the code sets it
      # (issue 0106), so a name of its own would name nothing.
      subject.diagnostics.errors.add place & " names " & name & ", which is no label, on an operand code sets"
      continue
    var labelAddress = value
    if name in addressByName:
      labelAddress = addressByName[name]
    elif name in subject.facts.refersDefines and subject.facts.refersDefines[name] != value:
      subject.diagnostics.errors.add place & ": " & name & " is " & asHexWord(subject.facts.refersDefines[name]) &
          " on another refers line, not " & asHexWord(value)
      continue
    else:
      subject.facts.refersDefines[name] = value
    if partner != -1 and labelAddress != value:
      # `<label + 1` reads differently in 64tass and mpu6502 (issue 0034).
      subject.diagnostics.errors.add place & " names " & name & ", at " & asHexWord(labelAddress) &
          ", but the address setup builds " & asHexWord(value)
      continue
    subject.facts.refers[address] = ResolvedRefers(name: name, labelAddress: labelAddress)
    if partner != -1:
      subject.facts.refers[partner] = ResolvedRefers(name: name, labelAddress: labelAddress)

proc dropSelfModifiedAutoLabels*(subject: Subject) =
  ## Drops the auto labels the tracing put on what a self-modified operand
  ## (`operandWriters`, issue 0106) names, unless something else refers
  ## there: the operand holds whatever it held when the image was taken, so
  ## it names nothing. Run after the refers lines are resolved.
  let referenced = subject.referencedAddresses()
  for address in subject.facts.operandWriters.keys:
    let target = subject.memory[address].area.target(subject)
    let label = if target == -1: nil else: subject.memory[target].label
    if label != nil and label.auto and target notin referenced:
      subject.memory[target].label = nil

proc findRoutineStarts*(subject: Subject) =
  ## The routine starts (issue 0195), into `Facts.routineStarts`. Run once
  ## the labels are final.
  subject.facts.routineStarts.clear()
  for location in subject.memory:
    let area = location.area
    if location.label.startsRoutine and (area.isInstruction and area.address == location.address or
        location.address in subject.facts.hiddenEntries):
      subject.facts.routineStarts.incl location.address
