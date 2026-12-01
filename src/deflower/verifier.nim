## Checks a written .asm against the image it came from (issue 0075):
## reassembles it with mpu6502 and reports the differing bytes and the gaps.

import std/[options, os, strutils]
import mpu6502
import printing, subject, memory_map, cross_references, operands

const
  shownDifferences = 10
  shownReferences = 3
  indexReach = 8
    ## An indexed operand this far below a gap, with only the gap's
    ## neighbour in between, may read into it.

proc operandText(instruction: Instruction, operand: int): string =
  ## The instruction as 64tass writes it, with numbers only.
  let text = operandSyntax(instruction.addressingMode, "$" & hexDigits(operand and 0xff, 2),
      "$" & hexDigits(operand, 4))
  (toLowerAscii($instruction.opcode) & " " & text).strip

proc text(subject: Subject, area: Area): string =
  let immediate = area.instruction.addressingMode == AddressingMode.Immediate
  operandText(area.instruction, if immediate: subject.image.byteAt(area.address + 1) else: area.target(subject))

proc decodes(subject: Subject, start, finish: int): string =
  ## What the gap's bytes decode to as legal instructions from its start:
  ## code up to a jmp, rts or rti inside it, or code filling it exactly.
  var address = start
  var count = 0
  while address < finish:
    let instruction = instructionByNr[subject.image.byteAt(address)]
    if instruction.isNone or instruction.get.illegal or instruction.get.opcode == Opcode.BRK:
      return ""
    let size = instruction.get.addressingMode.totalBytes
    if address + size > finish:
      return ""
    inc count
    if instruction.get.opcode in {Opcode.JMP, Opcode.RTS, Opcode.RTI}:
      var operand = -1
      if size == 3:
        operand = subject.image.byteAt(address + 1) or subject.image.byteAt(address + 2) shl 8
      return "decodes to " & $count & (if count == 1: " instruction" else: " instructions") & " up to " &
          operandText(instruction.get, operand) & " at $" & hexDigits(address, 4)
    address += size
  if count > 1: "decodes to " & $count & " instructions" else: ""

proc gapFacts(subject: Subject, start, finish: int): seq[string] =
  ## What is known about a gap (issue 0108): what ends before it, a label on
  ## it, a fill of one value, what it decodes to and what refers into it.
  if start > 0:
    let before = subject.peek(start - 1)
    if before != nil and before.isInstruction and before.endsFlow:
      result.add "after " & subject.text(before) & " at $" & hexDigits(before.address, 4)
    elif before != nil and before.isData:
      let name = before.labelFor(before.arrayStart, subject)
      let typeName = if before.dataType == dtUnknown: "untyped" else: $before.dataType
      result.add "after " & typeName & (if name.len > 0: " " & name else: "")
  let label = subject.memory[start].labelName
  if label.len > 0:
    result.add "labelled " & label
  var same = true
  for address in start + 1 ..< finish:
    if subject.image.byteAt(address) != subject.image.byteAt(start):
      same = false
  if same and finish - start > 1:
    let value = subject.image.byteAt(start)
    result.add $(finish - start) & (if value == 0: " zeroes" else: " times $" & hexDigits(value, 2))
  else:
    let decoded = subject.decodes(start, finish)
    if decoded.len > 0:
      result.add decoded
  var references: seq[string]
  # As the image holds them, whatever the .asm names them.
  for (at, target, source) in subject.references:
    case source
    of rsInstruction:
      let area = subject.memory[at].area
      let indexed = area.instruction.addressingMode in {AddressingMode.AbsoluteX, AddressingMode.AbsoluteY,
          AddressingMode.ZeroPageX, AddressingMode.ZeroPageY}
      var below = indexed and target < start and target >= start - indexReach
      if below:
        # Only the gap or the rest of the target's own array in between.
        let base = subject.memory[target].area
        for address in target + 1 ..< start:
          let between = subject.memory[address]
          if not subject.isGap(address) and (base == nil or between.area == nil or not base.isData or
              not between.area.isData or between.area.arrayStart != base.arrayStart):
            below = false
      if target in start ..< finish or below:
        let kind = case area.instruction.kind
          of rkCall: "called"
          of rkJump: "jumped to"
          of rkWrite: "written"
          of rkModify: "modified"
          else: "read"
        references.add kind & " by $" & hexDigits(at, 4) & " (" & subject.text(area) & ")"
    of rsAddr, rsRta:
      if target in start ..< finish:
        references.add "in the " & (if source == rsAddr: "addr" else: "rta") & " at $" & hexDigits(at, 4)
    of rsSetup:
      if target in start ..< finish:
        references.add "built by the address setup at $" & hexDigits(at, 4)
  if references.len == 0:
    result.add "no references"
  else:
    var shown = references[0 ..< min(references.len, shownReferences)].join(", ")
    if references.len > shownReferences:
      shown.add " and " & $(references.len - shownReferences) & " more"
    result.add shown

proc breakdown(subject: Subject): string =
  ## What the loaded bytes that aren't virtual are (issue 0114): code, text,
  ## typed data and plain bytes (untyped or unsized `byte` ranges, which
  ## only cover memory), and the auto labels.
  var code, text, typed, plain, autoLabels: int
  for location in subject.memory:
    if location.label != nil and location.label.auto:
      inc autoLabels
    let area = location.area
    if area == nil or not subject.image.loaded[location.address] or area.isVirtual:
      continue
    if area.isInstruction:
      inc code
    elif area.dataType in {dtScreencode, dtAscii}:
      inc text
    elif area.plain:
      inc plain
    else:
      inc typed
  "code " & $code & ", text " & $text & ", typed data " & $typed & ", plain bytes " & $plain &
      ", auto labels " & $autoLabels

proc verify*(subject: Subject, asmFile, basePath: string): bool =
  ## True when every emitted byte equals the image and there are no gaps.
  ## Names `asmFile` relative to `basePath`.
  let name = "Verify " & relativePath(asmFile, basePath)
  var segments: seq[Segment]
  try:
    segments = assemble(readFile(asmFile), proc (fileName: string): Option[seq[byte]] =
      let path = asmFile.parentDir / fileName
      if fileExists(path): some(cast[seq[byte]](readFile(path))) else: none(seq[byte]))
  except CatchableError as e:
    printOut(name & ": doesn't reassemble: " & e.msg)
    return false
  var emitted = 0
  var differences: seq[string]
  for segment in segments:
    for i in 0 ..< segment.data.len:
      let address = segment.loadAddress + i
      inc emitted
      if address > 0xffff or not subject.image.loaded[address]:
        differences.add "differ $" & hexDigits(address, 4) & " expected nothing got $" & hexDigits(int(segment.data[i]), 2)
      elif subject.image.byteAt(address) != int(segment.data[i]):
        differences.add "differ $" & hexDigits(address, 4) & " expected $" &
            hexDigits(subject.image.byteAt(address), 2) & " got $" & hexDigits(int(segment.data[i]), 2)
  var virtual = 0
  for location in subject.memory:
    if (if location.area != nil: location.area.isVirtual else: location.droppedVirtual):
      inc virtual
  let gaps = gaps(subject)
  printOut(name & ": " & $emitted & " bytes emitted, " & $differences.len & " differ, " & $virtual & " virtual, " &
      $gaps.len & (if gaps.len == 1: " gap" else: " gaps"))
  printOut("  " & breakdown(subject))
  for i in 0 ..< min(differences.len, shownDifferences):
    printOut(differences[i])
  if differences.len > shownDifferences:
    printOut("... " & $(differences.len - shownDifferences) & " more differ")
  for gap in gaps:
    printOut("gap " & range(gap[0], gap[1]) & " ; " & gapFacts(subject, gap[0], gap[1]).join("; "))
  differences.len == 0 and gaps.len == 0
