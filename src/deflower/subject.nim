## The memory being disassembled and its model (issue 0192): per address
## the area it belongs to, a label, a comment and a banked name, what the
## .flo lines say besides, and the queries on them. The Subject also holds
## the loaded image, the facts the later passes find and the diagnostics.

import std/[algorithm, sets, strutils, tables]
import mpu6502
import printing, image, facts, diagnostics
export image, facts, diagnostics

type
  DataType* = enum
    ## The type of a data element, with its size in bytes (`sizeInBytes`).
    dtScreencode = "screencode"
      ## Text (issue 0094) in Commodore screen codes (64tass's "screen").
    dtAscii = "ascii"
      ## Text in Commodore ASCII (64tass's "none").
    dtByte = "byte"
    dtWord = "word"
    dtLong = "long"
    dtDword = "dword"
    dtAddr = "addr"
    dtRta = "rta"
      ## A return address (issue 0038): an address minus one, as an rts
      ## dispatch table holds it, printed as 64tass's `.rta`. The address it
      ## returns to is traced as code.
    dtSbyte = "sbyte"
      ## Signed (two's-complement) numbers (issue 0037), printed as 64tass's
      ## `.char`, `.sint`, `.lint` (issue 0064) and `.dint`.
    dtSword = "sword"
    dtSlong = "slong"
    dtSdword = "sdword"
    dtUnknown = "unknown"
      ## A placeholder for memory that isn't understood yet (issue 0031): a
      ## `.flo` line with no explicit type keyword. Prints exactly like
      ## `dtByte`, but `isPlaceholder` marks it as fair game for any later,
      ## more specific annotation to silently narrow.

  Origin* = object
    ## Where what a .flo line says comes from (issue 0194): the file's own
    ## lines, or an included file's (issue 0078), numbered in file order.
    ## The default is own, as is everything Deflower makes up. `wins`
    ## decides between two.
    order: int
      ## 0 for an own line, else 1 + the included line's index.

  Label* = ref object
    ## The label on one address: its name, its origin and what kind it is.
    ## `startsRoutine` says whether it starts a routine (issue 0195).
    name*: string
    cheapLocal*: bool
      ## True for a name starting with `_` (issue 0143): a 64tass cheap local
      ## label, which doesn't start a scope and repeats from scope to scope.
    insideRoutine*: bool
      ## True for an auto label on a branch or jmp target that no jsr calls
      ## (issue 0084): a place inside a routine rather than the start of one.
    origin*: Origin
    codeLine*: bool
      ## True for the label of a code line, which names its code whether
      ## anything refers to it or not (issue 0142).
    auto*: bool
      ## True for a label Deflower made up (lXXXX, dXXXX, aXXXX), false for
      ## one from a .flo file (issue 0077).

  Parameter* = object
    ## One parameter in a routine's parameter list (issue 0068): data that
    ## follows each jsr to the routine, like `char[until $ff] text`.
    dataType*: DataType
    amount*: int
      ## The number of elements, when the size is fixed.
    terminator*: int
      ## The value of the last element, for a size like "until $ff": the
      ## data runs up to and including the first element that equals it.
      ## -1 for a fixed size.
    lengthByte*: bool
      ## True for a size like "char[lengthbyte]" (issue 0094): a length
      ## byte, then that many elements.
    name*: string
      ## Empty when the parameter has no name.

  Routine* = ref object
    ## What a code line says about calls to its address (issue 0068): the
    ## data that follows each jsr to it, and whether the call returns at all.
    parameters*: seq[Parameter]
    noReturn*: bool
      ## True when a jsr to the routine doesn't return: nothing after the
      ## call (or after its data) is traced.

  ExportRegion* = ref object
    ## Memory a `.flo` line exports to a binary file of its own (issue
    ## 0022): written to `<flo name>_out/<name>`, and included in the generated
    ## assembly with `.binary` instead of being printed as data. A `.prg`
    ## file starts with the region's start address as its load address.
    fileName*: string
    start*: int
    finish*: int
      ## Exclusive.

  CodeEntry* = object
    ## An address to trace from, and where the flow came from (issue 0077):
    ## the instruction that jumps, branches or calls there, or falls through
    ## to it, the rta element that returns there, or -1 for a .flo code line.
    address*: int
    source*: int
    fallsThrough*: bool
    origin*: Origin
      ## A code line's origin.

  AreaKind* = enum
    akData, akInstruction

  Area* = ref object
    ## The memory one data element or one instruction covers. Each address
    ## belongs to at most one area.
    address*: int
    size*: int
    case kind*: AreaKind
    of akData:
      dataType*: DataType
      virtual*: bool
      arrayLabel*: string
        ## The label of the array this element belongs to (empty if the .flo
        ## line that declared it had no name), and this element's index
        ## within that array. Baked in at creation time (issue 0033) so
        ## labelFor can compute a reference directly instead of scanning
        ## neighboring MemoryLocations for the nearest label.
      indexInArray*: int
      origin*: Origin
        ## The origin of the line that declared the element.
      exported*: ExportRegion
        ## The binary file this element is exported to (issue 0022), or nil.
      terminator*: int
        ## The value an [until n] size ended the array at (issue 0068), or -1.
      lengthByte*: bool
        ## True for an array sized by [lengthbyte] (issue 0094).
      plain*: bool
        ## True for an element of an untyped range or of a `byte` range
        ## without a size: memory only covered, not understood (issue 0114).
    of akInstruction:
      instruction*: Instruction
      alwaysTaken*: bool
        ## True for a branch the instruction before it decides is taken
        ## (issues 0144, 0155): it ends the flow like a jmp.

  MemoryLocation* = ref object
    address*: int
    area*: Area
    label*: Label
    comment*: seq[string]
      ## The comment lines from the .flo file, if any.
    commentOrigin*: Origin
      ## The origin of the comment's (last) line.
    droppedVirtual*: bool
      ## True when an included virtual area covered this byte but was
      ## dropped as unused: still covered, not a gap (issue 0075).
    banked*: Label
      ## The name of what is banked in over the RAM here when a jsr, jmp or
      ## branch goes here (issue 0102), or nil, and its comment lines.
    bankedComment*: seq[string]

  Subject* = ref object
    ## The run's image, its model, the facts found and the diagnostics.
    image*: Image
    memory*: seq[MemoryLocation]
    codeEntries*: seq[CodeEntry]
      ## The flows to trace that the .flo lines give, in order: the code
      ## lines and where rta elements return to.
    codeLines*: HashSet[int]
      ## The addresses of the code lines, own and included: entry points
      ## code we don't see may call.
    routines*: Table[int, Routine]
      ## What the .flo code lines say about calls to their address, by that
      ## address (issue 0068).
    refersNames*: Table[int, string]
      ## The name a refers line (issue 0152) gives the operand of an
      ## instruction, by its address; `Facts.refers` holds what it resolves
      ## to.
    exports*: seq[ExportRegion]
      ## The regions exported to binary files of their own (issue 0022).
    facts*: Facts
    diagnostics*: Diagnostics

func sizeInBytes*(dataType: DataType): int =
  case dataType
  of dtWord, dtAddr, dtRta, dtSword: 2
  of dtLong, dtSlong: 3
  of dtDword, dtSdword: 4
  else: 1

proc newAutoLabel*(name: string, insideRoutine: bool): Label =
  Label(name: name, insideRoutine: insideRoutine, auto: true)

proc newLabel*(name: string, origin: Origin): Label =
  ## A label from a .flo file; a leading `_` makes it a cheap local one.
  Label(name: name, cheapLocal: name.startsWith('_'), origin: origin)

func startsRoutine*(label: Label): bool =
  ## True when the label, on code, starts a routine (issue 0195): neither a
  ## cheap local label nor an auto label inside a routine.
  label != nil and not label.cheapLocal and not label.insideRoutine

const ownOrigin* = Origin(order: 0)

func includedOrigin*(index: int): Origin =
  ## The origin of the included line at this index in its run's lines.
  Origin(order: index + 1)

func isOwn*(origin: Origin): bool =
  ## True for the .flo file's own lines, false for an included file's.
  origin.order == 0

func wins*(new, old: Origin): bool =
  ## True when what a line of origin `new` says replaces what one of
  ## origin `old` said at the same place (issue 0194): an own line wins
  ## over any line, an included one only over an earlier included one.
  ## Included lines are weak (issue 0078).
  new.isOwn or not old.isOwn and new.order >= old.order

func headerSize*(region: ExportRegion): int =
  ## The size of the load address header in front of the bytes: 2 for a
  ## `.prg` file, 0 for a plain binary.
  if region.fileName.endsWith(".prg"): 2 else: 0

# Areas.

proc newDataArea*(address: int, dataType: DataType, isVirtual: bool, arrayLabel: string, indexInArray: int,
    origin = ownOrigin, region: ExportRegion = nil, terminator = -1, lengthByte = false): Area =
  Area(kind: akData, address: address, size: dataType.sizeInBytes, dataType: dataType, virtual: isVirtual,
      arrayLabel: arrayLabel, indexInArray: indexInArray, origin: origin, exported: region,
      terminator: terminator, lengthByte: lengthByte)

proc newInstructionArea*(address: int, instruction: Instruction): Area =
  Area(kind: akInstruction, address: address, size: instruction.addressingMode.totalBytes, instruction: instruction)

func lastOccupiedAddress*(area: Area): int =
  area.address + area.size - 1

func isData*(area: Area): bool =
  area != nil and area.kind == akData

func isInstruction*(area: Area): bool =
  area != nil and area.kind == akInstruction

func exportFileName(area: Area): string =
  if area.exported != nil: area.exported.fileName else: ""

proc `$`*(area: Area): string =
  result = asAddress(area.address) & " " & $area.size
  case area.kind
  of akData:
    result.add " " & $area.dataType
    if area.virtual:
      result.add " virtual"
    if area.exported != nil:
      result.add " export " & area.exported.fileName
  of akInstruction:
    result.add " " & toLowerAscii($area.instruction.opcode)

proc sameArea*(a, b: Area): bool =
  ## Two areas are equal when they describe the same memory the same way
  ## (same kind, address, size, and whatever else the kind adds), so a
  ## redundant re-annotation isn't flagged as a conflict in `registerArea`.
  if a == b:
    return true
  if a == nil or b == nil or a.kind != b.kind or a.address != b.address or a.size != b.size:
    return false
  case a.kind
  of akData:
    a.dataType == b.dataType and a.virtual == b.virtual and a.exportFileName == b.exportFileName
  of akInstruction:
    a.instruction.nr == b.instruction.nr

func isIncludedData*(area: Area): bool =
  ## True for a data element an included file declared (issue 0078): what
  ## the analysis leaves alone, and drops when nothing uses it.
  area.isData and not area.origin.isOwn

func isPlaceholder*(area: Area): bool =
  ## True for an area that only marks memory as "not yet understood" - a
  ## `.flo` line with no explicit type keyword (issue 0031). A placeholder
  ## may be silently narrowed by any later, more specific annotation
  ## (`registerArea`), and the flow analyser may decode straight through
  ## one. An exported range is fixed data, even without a type.
  area.kind == akData and area.dataType == dtUnknown and area.exported == nil

func isOwnData*(area: Area): bool =
  ## True for a typed data element the analysis can't override: one of the
  ## .flo file's own lines or one it found itself.
  area.isData and area.origin.isOwn and not area.isPlaceholder

func isVirtual*(area: Area): bool =
  ## True for an area declared `virtual` in the `.flo` file: memory the
  ## code uses but whose contents aren't part of the program. Its contents
  ## are never dumped; it's emitted as a 64tass `.virtual` reservation
  ## instead (issues 0045, 0046).
  area.kind == akData and area.virtual

func endsFlow*(area: Area): bool =
  ## True when execution can't fall through to the next instruction: jmp,
  ## rts, rti and brk (issue 0073), and a branch that is always taken
  ## (issues 0144, 0155).
  area.kind == akInstruction and
      (area.instruction.opcode in {Opcode.JMP, Opcode.RTS, Opcode.RTI, Opcode.BRK} or area.alwaysTaken)

func arrayStart*(area: Area): int =
  ## The address of the first element of the array this element belongs to.
  area.address - area.indexInArray * area.size

func isInSameArray*(area: Area, other: Area, index: int): bool =
  ## True when `other` is element `index` of the same array as `area`.
  other.isData and other.dataType == area.dataType and other.indexInArray == index and
      other.arrayLabel == area.arrayLabel

func labelName*(location: MemoryLocation): string =
  ## The label's name, or empty when there is no label here.
  if location.label != nil: location.label.name else: ""

proc labelFor*(area: Area, address: int, subject: Subject): string =
  ## The name an operand refers to `address` inside the area by, or empty.
  ##
  ## A label on the address itself always wins. Else a data element names
  ## it by its array's label plus the offset (issue 0033), and an
  ## instruction by the label on its first byte plus the offset (issue
  ## 0067).
  let directLabel = subject.memory[address].labelName
  if directLabel.len > 0:
    return directLabel
  case area.kind
  of akData:
    if area.arrayLabel.len == 0:
      return ""
    let offset = area.indexInArray * area.size + (address - area.address)
    if offset == 0:
      return area.arrayLabel
    area.arrayLabel & " + $" & hex(offset)
  of akInstruction:
    let offset = address - area.address
    let label = subject.memory[area.address].labelName
    if label.len == 0:
      return ""
    if offset == 0:
      return label
    label & " + " & $offset

proc labelAddressFor*(area: Area, address: int, subject: Subject): int =
  ## The address of the label `labelFor` names `address` by, or -1 when it
  ## has none: the place a reference to `address` is listed as a
  ## cross-reference (issue 0076).
  if subject.memory[address].label != nil:
    return address
  case area.kind
  of akData:
    if area.arrayLabel.len > 0: area.arrayStart else: -1
  of akInstruction:
    if subject.memory[area.address].label != nil: area.address else: -1

# The subject.

proc newSubject*(): Subject =
  result = Subject(image: newImage())
  result.memory = newSeq[MemoryLocation](memorySize)
  for i in 0 ..< memorySize:
    result.memory[i] = MemoryLocation(address: i)

proc peek*(subject: Subject, address: int): Area =
  subject.memory[address].area

func pointerHighByte*(pointer: int): int =
  ## Where `jmp (pointer)` reads the high byte of its destination: the next
  ## address, but in the same page, as on the 6502 (issue 0139).
  (pointer and 0xff00) or ((pointer + 1) and 0xff)

proc registerArea*(subject: Subject, area: Area) =
  for a in 0 ..< area.size:
    let address = a + area.address
    let existing = subject.memory[address].area
    if existing != nil and not sameArea(existing, area) and not existing.isPlaceholder:
      subject.diagnostics.errors.add "Area conflict at " & asHexWord(address) & ": " & $area & " overwrites " & $existing
    subject.memory[address].area = area

proc ensureLabelled(subject: Subject, address: int, contentHint: string, insideRoutine: bool) =
  let location = subject.memory[address]
  if location.label == nil:
    location.label = newAutoLabel(contentHint & toUpperAscii(hexDigits(address, 4)), insideRoutine)

proc ensureLabelled*(subject: Subject, address: int, contentHint: string, referencedFromAddress: int) =
  subject.ensureLabelled(address, contentHint, false)

proc labelBranchTarget*(subject: Subject, address: int) =
  ## Labels a branch target that isn't traced (issue 0155), as tracing it
  ## would.
  if subject.memory[address].banked == nil:
    subject.ensureLabelled(address, "l", true)

proc labelDataReference*(subject: Subject, target: int, referencingAddress: int) =
  ## Labels the target of a data reference, unless it is free memory, an
  ## area from an included file, or already has a name.
  let area = subject.peek(target)
  if area == nil or area.isIncludedData or area.labelFor(target, subject).len > 0:
    return
  subject.ensureLabelled(target, "d", referencingAddress)

proc addPotentialCodeLocation*(subject: Subject, entries: var seq[CodeEntry], address: int, labelIt: bool,
    referencingAddress: int) =
  ## Code to trace at `address`, reached from the instruction at
  ## `referencingAddress`, onto `entries`. Pushed even onto memory an area covers, so the
  ## analyser can warn about a jump into data or into the middle of an
  ## instruction (issue 0077); it only decodes free memory and placeholders
  ## (issue 0055).
  if labelIt and subject.memory[address].banked != nil:
    # Something else is banked in there (issue 0102).
    subject.facts.usedBanked.incl address
    return
  if labelIt:
    subject.ensureLabelled(address, "l", true)
  entries.add CodeEntry(address: address, source: referencingAddress,
      fallsThrough: not labelIt)

proc addCallTarget*(subject: Subject, entries: var seq[CodeEntry], address: int, referencingAddress: int) =
  ## A jsr target: code to trace, and the start of a routine, so its label
  ## starts a routine even when a branch or jmp labelled it first.
  subject.addPotentialCodeLocation(entries, address, true, referencingAddress)
  let location = subject.memory[address]
  if location.banked == nil and location.label.insideRoutine:
    location.label = newAutoLabel(location.label.name, false)

proc returnAddressAt*(subject: Subject, address: int): int =
  ## The address an rts returns to through the rta value at `address`.
  (subject.image.wordAt(address) + 1) and 0xffff

proc addReturnAddress*(subject: Subject, entries: var seq[CodeEntry], area: Area) =
  ## Traces where an rta element (issue 0038) returns to, as the start of a
  ## routine: an rts dispatch table's entries are its handlers.
  if area.dataType == dtRta and not area.isVirtual:
    subject.addCallTarget(entries, subject.returnAddressAt(area.address), area.address)

proc bytesOf*(subject: Subject, region: ExportRegion): seq[byte] =
  ## The contents of `region`'s file: the bytes as the image loaded them,
  ## after the start address for a .prg file.
  let header = region.headerSize
  result = newSeq[byte](header + region.finish - region.start)
  if header == 2:
    result[0] = byte(region.start and 0xff)
    result[1] = byte((region.start shr 8) and 0xff)
  for i in header ..< result.len:
    result[i] = byte(subject.image.byteAt(region.start + i - header))

proc target*(area: Area, subject: Subject): int =
  ## The address the operand of the instruction in `area` names, or -1 for
  ## an instruction without one. For an indirect mode that is the pointer,
  ## not where it points.
  let byte1 = subject.image.byteAt(area.address + 1)
  case area.instruction.addressingMode
  of AddressingMode.ZeroPage, AddressingMode.ZeroPageX, AddressingMode.ZeroPageY, AddressingMode.IndX,
      AddressingMode.IndY:
    byte1
  of AddressingMode.Absolute, AddressingMode.AbsoluteX, AddressingMode.AbsoluteY, AddressingMode.Indirect:
    word(byte1, subject.image.byteAt(area.address + 2))
  of AddressingMode.Relative:
    branchTarget(area.address, byte1)
  of AddressingMode.Immediate, AddressingMode.Jam, AddressingMode.Accumulator, AddressingMode.None:
    -1

proc bankedTarget*(subject: Subject, area: Area): int =
  ## The target of the jsr, jmp or branch in `area` when a banked line names
  ## it (issue 0102), or -1: the flow goes to what is banked in there, not
  ## to the RAM.
  let flow = area.instruction.memoryAccess == MemoryAccess.Flow and
      area.instruction.addressingMode != AddressingMode.Indirect
  let target = if flow: area.target(subject) else: -1
  if target != -1 and subject.memory[target].banked != nil: target else: -1

proc isVirtualAt*(subject: Subject, address: int): bool =
  let area = subject.peek(address)
  area != nil and area.isVirtual

proc isAnnotated*(subject: Subject, address: int): bool =
  ## True when a label or comment is attached to `address`.
  subject.memory[address].label != nil or subject.memory[address].comment.len > 0

proc firstAnnotatedAddressInside*(subject: Subject, start, finish: int): int =
  ## The first address after `start` and before `finish` with a label or
  ## comment, or `finish` when there is none.
  for address in start + 1 ..< finish:
    if subject.isAnnotated(address):
      return address
  finish

proc continuesRun*(subject: Subject, area: Area, address: int): bool =
  ## True when the run of data `area` is part of carries on at `address`:
  ## an element of the same type, virtual or not like `area`, starts there,
  ## and no label or comment interrupts the run.
  if address >= memorySize or subject.isAnnotated(address):
    return false
  let next = subject.peek(address)
  next.isData and next.address == address and next.dataType == area.dataType and
      next.isVirtual == area.isVirtual

proc continuesArray*(subject: Subject, area: Area, address: int): bool =
  ## True when the next element of the array `area` belongs to starts at
  ## `address`. A label there doesn't interrupt the array's dump: it is
  ## printed as an address define after the array (issue 0028). A comment
  ## without a label still does.
  if address >= memorySize or (subject.memory[address].comment.len > 0 and subject.memory[address].label == nil):
    return false
  let next = subject.peek(address)
  next != nil and next.address == address and next.isVirtual == area.isVirtual and
      area.isInSameArray(next, area.indexInArray + 1)

proc endOfRun*(subject: Subject, first: Area): int =
  ## The (exclusive) end of the run of same-type elements starting at
  ## `first`: it stops before an element that differs or carries its own
  ## label/comment, and after an element with a label/comment somewhere
  ## inside it, so that annotation can still be printed.
  result = first.address + first.size
  while subject.firstAnnotatedAddressInside(result - first.size, result) == result and
      subject.continuesRun(first, result):
    result += first.size

proc endOfArray*(subject: Subject, element: Area): int =
  ## The (exclusive) end of the array `element` belongs to: the elements one
  ## `.flo` line declared.
  result = element.arrayStart
  var index = 0
  while result < memorySize and element.isInSameArray(subject.peek(result), index):
    result += element.size
    inc index

proc isPrintedBanked*(subject: Subject, address: int): bool =
  ## True when the banked name at `address` (issue 0102) is printed: one of
  ## the .flo file's own, or an included one the flow goes to.
  let banked = subject.memory[address].banked
  banked != nil and (banked.origin.isOwn or address in subject.facts.usedBanked)

proc changesTarget*(instruction: Instruction): bool =
  ## True when the instruction writes or modifies the memory its operand
  ## names (`target`), not only a pointer there.
  instruction.memoryAccess in {MemoryAccess.Write, MemoryAccess.ReadModifyWrite} and
      instruction.addressingMode notin {AddressingMode.IndX, AddressingMode.IndY, AddressingMode.Indirect}

proc findOperandWriters*(subject: Subject): Table[int, seq[int]] =
  ## The instructions that write or modify another instruction's operand
  ## bytes (issue 0106), sorted, by the address of the instruction they
  ## change. A branch offset doesn't count: its target is code either way.
  for location in subject.memory:
    let writer = location.area
    if not writer.isInstruction or writer.address != location.address or not writer.instruction.changesTarget:
      continue
    let target = writer.target(subject)
    let written = if target == -1: nil else: subject.memory[target].area
    if written.isInstruction and written.address != target and
        written.instruction.addressingMode != AddressingMode.Relative:
      let writers = addr result.mgetOrPut(written.address, @[])
      if writer.address notin writers[]:
        writers[].add writer.address
        writers[].sort()

func isImmediateLoad*(instruction: Instruction): bool =
  ## True for `lda #`, `ldx #` and `ldy #`: one register set to the operand.
  instruction.addressingMode == AddressingMode.Immediate and instruction.registersRead == {} and
      instruction.registersWritten.card == 1

proc instructionBefore*(subject: Subject, address: int): Area =
  ## The decoded instruction that ends right before `address`, or nil.
  for size in 1 .. 3:
    if address - size >= 0:
      let area = subject.memory[address - size].area
      if area.isInstruction and area.address == address - size and area.size == size:
        return area

proc immediateLoadBefore*(subject: Subject, address: int, register: Register): int =
  ## The constant an immediate load puts in `register` in the code that runs
  ## straight into `address`, or -1. Looking back, an instruction that may
  ## change the register, a jsr, the end of a flow, a label (code entered
  ## there) or a hidden instruction's entry (issue 0145) gives -1, and so
  ## does a load whose operand code writes. A branch that falls through
  ## leaves the register as it is.
  var current = address
  while true:
    let area = subject.instructionBefore(current)
    if area == nil or area.endsFlow:
      return -1
    for inside in area.address + 1 ..< area.address + area.size:
      if inside in subject.facts.hiddenEntries:
        return -1
    let instruction = area.instruction
    if instruction.isImmediateLoad and register in instruction.registersWritten:
      return if subject.facts.operandModified(area.address): -1 else: subject.image.byteAt(area.address + 1)
    if register in instruction.registersWritten or instruction.opcode == Opcode.JSR or
        subject.memory[area.address].label != nil:
      return -1
    current = area.address

proc isSkeletonRange*(area: Area): bool =
  ## True for an untouched_ or unused_ range of the .flo file's own, as
  ## --init writes them (issue 0103).
  area.isVirtual and area.origin.isOwn and area.arrayLabel.len > 0 and
      (area.arrayLabel.startsWith("untouched_") or area.arrayLabel.startsWith("unused_"))
