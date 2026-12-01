## What an instruction's operand, an .addr or an .rta value refers to,
## decided once for every output (issue 0190), and what follows from it
## for the included names and the skeleton ranges.

import std/[algorithm, sequtils, sets, strutils, tables]
import printing, subject

type
  OperandKind* = enum
    okNone
      ## Names no address: no operand, or an immediate that is no address
      ## setup's.
    okNumeric
      ## An operand code sets (issue 0106): it names nothing.
    okRefers
      ## Named by a refers line (issue 0152).
    okBanked
      ## A banked name (issue 0102): a flow target, .addr or .rta value.
    okSetup
      ## The low or high byte of an address an address setup builds (issue
      ## 0074).
    okAddress
      ## The address itself, by the label it has, if any.

  SetupHalf* = enum
    shNone, shLow, shHigh

  OperandRef* = object
    target*: int
      ## The address the operand names or builds, or the value: -1 for none.
    labelAddress*: int
      ## The address of the label the reference prints, or -1: the refers
      ## line's label, a setup's label on the built address itself.
    name*: string
      ## The refers or banked name, or the name a setup prints.
    half*: SetupHalf
      ## The byte of an address setup's immediate, also under a refers line.
    case kind*: OperandKind
    of okRefers:
      own*: bool
        ## True for a name of its own, which names no label.
    else:
      discard

  ReferenceSource* = enum
    rsInstruction, rsAddr, rsRta, rsSetup

  Reference* = tuple
    at: int
      ## The instruction or data element, or a setup's low byte load.
    target: int
    source: ReferenceSource

proc labelAddress*(subject: Subject, address: int): int =
  ## The address of the label a reference to `address` is listed at and
  ## printed by, or -1.
  let area = subject.peek(address)
  if area != nil: area.labelAddressFor(address, subject)
  elif subject.memory[address].label != nil: address
  else: -1

proc exactLabel(subject: Subject, address: int): string =
  ## The label on `address` itself, or empty, also for "label + offset".
  let area = subject.memory[address].area
  let label = if area == nil: subject.memory[address].labelName else: area.labelFor(address, subject)
  if ' ' in label: "" else: label

proc bankedValueName(subject: Subject, address: int): string =
  ## The banked name for an address as a value (issue 0102): an .addr value
  ## or what an address setup builds, like the KERNAL's IRQ handler put in
  ## the IRQ vector. Empty when there is none, or when the RAM has a label
  ## on the address itself, which wins.
  let banked = subject.memory[address].banked
  if banked == nil or subject.exactLabel(address).len > 0: "" else: banked.name

proc setupHalf(subject: Subject, address: int): (SetupHalf, int) =
  if address in subject.facts.lowByteSetups: (shLow, subject.facts.lowByteSetups[address])
  elif address in subject.facts.highByteSetups: (shHigh, subject.facts.highByteSetups[address])
  else: (shNone, -1)

proc resolveInstruction(subject: Subject, area: Area): OperandRef =
  let (half, built) = subject.setupHalf(area.address)
  let target = if half != shNone: built else: area.target(subject)
  if area.address in subject.facts.refers:
    let refers = subject.facts.refers[area.address]
    return OperandRef(kind: okRefers, target: target, labelAddress: refers.labelAddress, name: refers.name,
        half: half, own: refers.name in subject.facts.refersDefines)
  if subject.facts.operandModified(area.address):
    return OperandRef(kind: okNumeric, target: area.target(subject), labelAddress: -1)
  if subject.bankedTarget(area) != -1:
    return OperandRef(kind: okBanked, target: target, labelAddress: -1, name: subject.memory[target].banked.name)
  if half != shNone:
    var name = subject.exactLabel(built)
    let labelAddress = if name.len > 0: built else: -1
    if name.len == 0:
      name = subject.bankedValueName(built)
    return OperandRef(kind: okSetup, target: built, labelAddress: labelAddress, name: name, half: half)
  if target == -1:
    return OperandRef(kind: okNone, target: -1, labelAddress: -1)
  OperandRef(kind: okAddress, target: target, labelAddress: subject.labelAddress(target))

proc resolveOperand*(subject: Subject, area: Area): OperandRef =
  ## What the operand of the instruction in `area`, or its .addr or .rta
  ## value, refers to, as every output prints it. Labels change until the
  ## included ones are dropped, so it is worked out on every call.
  if area.isInstruction:
    return subject.resolveInstruction(area)
  if area.dataType notin {dtAddr, dtRta}:
    return OperandRef(kind: okNone, target: -1, labelAddress: -1)
  let value = if area.dataType == dtAddr: subject.image.wordAt(area.address) else: subject.returnAddressAt(area.address)
  let banked =
    if area.dataType == dtAddr: subject.bankedValueName(value)
    elif subject.memory[value].banked != nil: subject.memory[value].banked.name
    else: ""
  if banked.len > 0:
    OperandRef(kind: okBanked, target: value, labelAddress: -1, name: banked)
  else:
    OperandRef(kind: okAddress, target: value, labelAddress: subject.labelAddress(value))

iterator references*(subject: Subject): Reference =
  ## Every address the image refers to, as it holds it: an instruction's
  ## operand, .addr and .rta values (virtual ones too), by address, then
  ## the addresses the address setups build.
  for location in subject.memory:
    let area = location.area
    if area == nil or area.address != location.address:
      continue
    if area.isInstruction:
      let target = area.target(subject)
      if target != -1:
        yield (area.address, target, rsInstruction)
    elif area.dataType == dtAddr:
      yield (area.address, subject.image.wordAt(area.address), rsAddr)
    elif area.dataType == dtRta:
      yield (area.address, subject.returnAddressAt(area.address), rsRta)
  for low, built in subject.facts.lowByteSetups:
    yield (low, built, rsSetup)

proc referencedAddresses*(subject: Subject): HashSet[int] =
  ## Every address an instruction's operand names, a (not virtual) .addr
  ## value holds, an .rta value returns to, and the address an address
  ## setup builds when its label would be on that address itself.
  for reference in subject.references:
    if reference.source in {rsAddr, rsRta}:
      if not subject.isVirtualAt(reference.at):
        result.incl reference.target
      continue
    let operand = subject.resolveOperand(subject.memory[reference.at].area)
    case operand.kind
    of okRefers:
      if not operand.own:
        result.incl operand.labelAddress
    of okAddress:
      result.incl operand.target
    of okSetup:
      # Only a label on the address itself prints (issue 0034).
      if operand.labelAddress != -1:
        result.incl operand.target
    else:
      discard

proc includedVirtualArea(subject: Subject, address: int): Area =
  let area = subject.memory[address].area
  if area.isIncludedData and area.isVirtual: area else: nil

proc dropUnusedIncludes*(subject: Subject) =
  ## Drops what included files declared but nothing uses (issue 0078),
  ## after the flow analysis: a virtual array without a name or that no
  ## instruction operand or .addr value points into, and a label no operand
  ## or .addr value prints, unless it starts an instruction. An included
  ## comment goes with its label.
  ## Included areas still stopped the tracing before this.
  let targets = subject.referencedAddresses()
  var usedArrays: HashSet[int]
  for target in targets:
    let area = subject.includedVirtualArea(target)
    if area != nil and area.arrayLabel.len > 0:
      usedArrays.incl area.arrayStart
  for address in 0 ..< memorySize:
    let area = subject.includedVirtualArea(address)
    if area != nil and area.arrayStart notin usedArrays:
      subject.memory[address].area = nil
      subject.memory[address].droppedVirtual = true
  var labelAddresses: HashSet[int]
  for target in targets:
    let area = subject.peek(target)
    labelAddresses.incl(if area != nil: area.labelAddressFor(target, subject) else: target)
  for location in subject.memory:
    let area = location.area
    let onIncludedArea = area.isIncludedData and not area.isVirtual
    # A label on an instruction's first byte always prints, as a code line's
    # (issue 0163).
    let onCodeLine = area.isInstruction and location.label != nil and area.address == location.address
    if location.label != nil and not location.label.origin.isOwn and not onIncludedArea and not onCodeLine and
        location.address notin labelAddresses:
      location.label = nil
    if not location.commentOrigin.isOwn and (location.label == nil or location.label.origin.isOwn) and
        not onIncludedArea and not onCodeLine:
      location.comment = @[]
      location.commentOrigin = ownOrigin

proc markUsedBankedNames*(subject: Subject) =
  ## Adds the banked names (issue 0102) a refers line, an .addr value or an
  ## address setup prints to `usedBanked`, which already holds the flow
  ## targets the tracing found. Run after `dropUnusedIncludes`: a value
  ## prints a banked name only where the RAM has no label left.
  for refers in subject.facts.refers.values:
    let banked = subject.memory[refers.labelAddress].banked
    if banked != nil and banked.name == refers.name:
      subject.facts.usedBanked.incl refers.labelAddress
  for reference in subject.references:
    if reference.source notin {rsAddr, rsSetup} or subject.isVirtualAt(reference.at):
      continue
    let operand = subject.resolveOperand(subject.memory[reference.at].area)
    if operand.kind == okBanked or operand.kind == okSetup and operand.labelAddress == -1 and operand.name.len > 0:
      subject.facts.usedBanked.incl operand.target

proc warnUsedSkeletonRanges*(subject: Subject) =
  ## Warns about the untouched_ and unused_ ranges of an --init skeleton
  ## that an instruction's operand names (issue 0103): they are virtual, so
  ## a wrong one hides what the program uses there.
  var users: Table[int, seq[string]]
  for reference in subject.references:
    if reference.source != rsInstruction:
      continue
    let area = subject.memory[reference.at].area
    let operand = subject.resolveOperand(area)
    if operand.kind != okAddress:
      continue
    # An included label names what is really there, like a KERNAL routine
    # in the ROM over the RAM.
    let target = operand.target
    let label = subject.memory[target].label
    let targetArea = subject.memory[target].area
    if targetArea.isData and targetArea.isSkeletonRange and (label == nil or label.origin.isOwn):
      let user = asHexWord(area.address)
      let users = addr users.mgetOrPut(targetArea.arrayStart, @[])
      if user notin users[]:
        users[].add user
  var starts = toSeq(users.keys)
  starts.sort()
  for start in starts:
    subject.diagnostics.warn(start, subject.memory[start].area.arrayLabel & " is used by " & users[start].join(", "))
