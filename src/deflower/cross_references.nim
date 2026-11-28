## Which instructions refer to each label (issue 0076), printed as comment
## lines above it, each named by the nearest routine label before it.

import std/tables
import mpu6502
import printing, subject

type
  ReferenceKind* = enum
    rkCall = "called by"
    rkJump = "jumped to by"
    rkRead = "read by"
    rkWrite = "written by"
    rkModify = "modified by"

  Referrers = array[ReferenceKind, seq[string]]
    ## The names, in the order they were found, without doubles.

  CrossReferences* = object
    referrersByLabelAddress: Table[int, Referrers]
    referrersByBankedAddress: Table[int, Referrers]
      ## The references to banked names (issue 0102), by their address: the
      ## RAM's own label there may have references of its own.
    pointersByHighByteAddress: Table[int, seq[string]]
      ## The pointers whose high byte a `jmp ($xxff)` reads a page back
      ## (issue 0139), by the label address of that byte.

const
  writes = {Opcode.STA, Opcode.STX, Opcode.STY, Opcode.SAX, Opcode.AHX, Opcode.SHX, Opcode.SHY, Opcode.TAS}
  modifies = {Opcode.INC, Opcode.DEC, Opcode.ASL, Opcode.LSR, Opcode.ROL, Opcode.ROR, Opcode.SLO, Opcode.RLA,
      Opcode.SRE, Opcode.RRA, Opcode.DCP, Opcode.ISC}

proc kind*(instruction: Instruction): ReferenceKind =
  ## What the instruction does with the address its operand names. An
  ## indirect mode only reads the pointer there, whatever the instruction
  ## does with the memory it points to.
  case instruction.addressingMode
  of AddressingMode.IndX, AddressingMode.IndY, AddressingMode.Indirect:
    return rkRead
  of AddressingMode.Relative:
    return rkJump
  else:
    discard
  let opcode = instruction.opcode
  if opcode == Opcode.JSR: rkCall
  elif opcode == Opcode.JMP: rkJump
  elif opcode in writes: rkWrite
  elif opcode in modifies: rkModify
  else: rkRead

proc changesTarget*(instruction: Instruction): bool =
  ## True when the instruction writes or modifies the memory its operand
  ## names, not only a pointer there.
  instruction.kind in {rkWrite, rkModify}

proc referrerAddress(area: Area, subject: Subject): int =
  ## The address of the nearest routine label at or before the instruction
  ## in `area`, looking back through the instructions right before it,
  ## past the inline data of a call (issue 0068) and past the untraced bytes
  ## after a branch that is always taken, or -1 when that code has none.
  var current = area
  while true:
    let location = subject.memory[current.address]
    if location.label != nil and not location.label.local:
      return current.address
    var previous = if current.address > 0: subject.peek(current.address - 1) else: nil
    if current.address in subject.callsByReturnAddress:
      previous = subject.peek(subject.callsByReturnAddress[current.address])
    if previous == nil:
      # Past the untraced bytes after a branch that is always taken (issues
      # 0144, 0155), as past the instruction they would have been.
      var address = current.address - 1
      while address > 0 and subject.peek(address) == nil:
        dec address
      let before = subject.peek(address)
      if before.isInstruction and before.alwaysTaken:
        previous = before
    if not previous.isInstruction:
      return -1
    current = previous

proc referrerName*(area: Area, subject: Subject): string =
  ## The routine label of the code the instruction in `area` is in, or its
  ## address.
  let address = referrerAddress(area, subject)
  if address != -1: subject.memory[address].labelName else: asHexWord(area.address)

proc addName(referrers: var Referrers, kind: ReferenceKind, name: string) =
  if name notin referrers[kind]:
    referrers[kind].add name

proc labelAddress(subject: Subject, address: int): int =
  ## The address of the label a reference to `address` is listed at, or -1.
  let area = subject.peek(address)
  if area != nil: area.labelAddressFor(address, subject)
  elif subject.memory[address].label != nil: address
  else: -1

proc addHighByte(references: var CrossReferences, pointer: int, subject: Subject) =
  let labelAddress = subject.labelAddress(pointerHighByte(pointer))
  if labelAddress == -1:
    return
  let name = subject.memory[pointer].labelName
  let line = "high byte of the pointer at " & (if name.len > 0: name else: asHexWord(pointer))
  var lines = addr references.pointersByHighByteAddress.mgetOrPut(labelAddress, @[])
  if line notin lines[]:
    lines[].add line

proc add(references: var CrossReferences, area: Area, subject: Subject) =
  var target = area.target(subject)
  # A refers line (issue 0152) names the label itself; a name of its own
  # has no label to list the reference above.
  var name = ""
  if area.address in subject.refersLabels:
    name = subject.refersNames[area.address]
    if name in subject.refersDefines or area.instruction.addressingMode == AddressingMode.Immediate:
      return
    target = subject.refersLabels[area.address]
  elif target == -1 or subject.operandModified(area.address):
    return
  let named = name.len > 0
  if area.instruction.addressingMode == AddressingMode.Indirect and pointerHighByte(target) != target + 1:
    references.addHighByte(target, subject)
  let referrerAddress = referrerAddress(area, subject)
  let referrer = if referrerAddress != -1: subject.memory[referrerAddress].labelName else: asHexWord(area.address)
  let banked = subject.memory[target].banked
  if (if named: banked != nil and banked.name == name
      else: subject.bankedTarget(area) != -1):
    references.referrersByBankedAddress.mgetOrPut(target, default(Referrers)).addName(area.instruction.kind, referrer)
    return
  let labelAddress = subject.labelAddress(target)
  if labelAddress == -1 or labelAddress == referrerAddress:
    return
  references.referrersByLabelAddress.mgetOrPut(labelAddress, default(Referrers)).addName(area.instruction.kind,
      referrer)

proc newCrossReferences*(subject: Subject): CrossReferences =
  for location in subject.memory:
    if location.area.isInstruction and location.area.address == location.address:
      result.add(location.area, subject)

proc lines(referrers: Referrers): seq[string] =
  for kind in ReferenceKind:
    if referrers[kind].len > 0:
      var line = $kind & ": "
      for i, name in referrers[kind]:
        if i > 0:
          line.add ", "
        line.add name
      result.add line

proc linesFor*(references: CrossReferences, address: int): seq[string] =
  ## The comment lines listing the references to the label at `address`,
  ## one per kind, or none.
  result = references.pointersByHighByteAddress.getOrDefault(address)
  if address in references.referrersByLabelAddress:
    result.add lines(references.referrersByLabelAddress[address])

proc bankedLinesFor*(references: CrossReferences, address: int): seq[string] =
  ## The comment lines listing the jumps and calls to the banked name at
  ## `address` (issue 0102), one per kind, or none.
  if address in references.referrersByBankedAddress:
    result = lines(references.referrersByBankedAddress[address])
