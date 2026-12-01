## Applies a run's `.flo` annotation lines to its Subject (issue 0192):
## labels, comments, data areas and code entries. Where two lines meet, the
## origins decide which one stays (`wins`, issue 0194): the including
## file's own lines over included ones (issue 0078). `settleAnnotations`
## settles what depends on all the lines after.

import std/[strutils, tables, sets]
import printing, subject, flo_lines

proc exportRegion(subject: Subject, fileName: string, start, finish: int): ExportRegion =
  ## Registers the region from `start` to `finish` (exclusive) for export
  ## to `fileName` (issue 0022), or reports why it can't be, giving nil:
  ## the file must hold bytes the image loaded.
  if finish > memorySize:
    subject.diagnostics.errors.add "Exported " & fileName & " at " & asHexWord(start) & " runs past $ffff"
    return nil
  for address in start ..< finish:
    if not subject.image.loaded[address]:
      subject.diagnostics.errors.add "Exported " & fileName & " at " & asHexWord(start) &
          " holds memory the image doesn't load, at " & asHexWord(address)
      return nil
  result = ExportRegion(fileName: fileName, start: start, finish: finish)
  subject.exports.add result

func wins(origin: Origin, area: Area): bool =
  ## True when a line of `origin` wins over the area: only data areas come
  ## from lines.
  area == nil or area.isData and origin.wins(area.origin)

func wins(origin: Origin, label: Label): bool =
  label == nil or origin.wins(label.origin)

proc losesTo(subject: Subject, origin: Origin, start, finish: int): bool =
  ## True when an area a line of `origin` doesn't win over covers part of
  ## the memory from `start` to `finish` (exclusive).
  for a in start ..< finish:
    if not origin.wins(subject.memory[a].area):
      return true
  false

proc losesInside(subject: Subject, origin: Origin, address: int): bool =
  ## True when an area a line of `origin` doesn't win over covers `address`
  ## but starts before it, like the high byte of a word: a name there would
  ## replace the word's own name in the operands.
  let area = subject.memory[address].area
  area != nil and area.address != address and not origin.wins(area)

func givesWay(origin: Origin, name: string, other: Label): bool =
  ## True when an included name repeats the other name at its address, a
  ## label the banked name or the other way round (issue 0102): they name
  ## the same routine, so only the other one stays.
  not origin.isOwn and other != nil and other.name == name

proc dataEnd(subject: Subject, annotation: Annotation): int =
  ## The (exclusive) end of the memory a data line covers, or -1 when it
  ## can't be worked out; annotate reports why.
  let size = annotation.lineType.dataType.sizeInBytes
  if annotation.addressEnd != -1:
    return min(annotation.addressEnd, memorySize)
  var amount = annotation.amount
  if annotation.terminator != -1:
    amount = subject.image.countUntil(annotation.address, size, annotation.terminator)
  elif annotation.lengthByte:
    amount = if subject.image.isLoaded(annotation.address, 1): 1 + subject.image.byteAt(annotation.address) else: -1
  if amount <= 0: -1 else: min(annotation.address + amount * size, memorySize)

proc keepNameless(subject: Subject, elements: seq[Area], start, finish: int) =
  ## Keeps the elements of an included array that lie outside `start` to
  ## `finish` (exclusive), without the array's name (issue 0150), so they
  ## still cover their memory but no operand prints a name the output
  ## doesn't define. Each run of them is an array of its own.
  var index = 0
  for element in elements:
    if element.address < finish and element.address + element.size > start:
      index = 0
      continue
    element.arrayLabel = ""
    element.indexInArray = index
    inc index

proc unnameIncludedArrays(subject: Subject, origin: Origin, start, finish: int) =
  ## A line replaces an included one it wins over where they overlap
  ## (issue 0150): the included array loses its elements there, and its
  ## name and comment everywhere.
  var a = start
  while a < finish:
    let existing = subject.memory[a].area
    if not existing.isIncludedData or not origin.wins(existing.origin):
      inc a
      continue
    let arrayStart = existing.arrayStart
    let name = existing.arrayLabel
    var elements: seq[Area]
    var b = arrayStart
    while b < memorySize:
      let area = subject.memory[b].area
      if not area.isIncludedData or area.arrayLabel != name or
          area.arrayStart != arrayStart:
        break
      if area.address == b:
        elements.add area
      inc b
    for element in elements:
      if element.address < finish and element.address + element.size > start:
        for c in element.address ..< element.address + element.size:
          subject.memory[c].area = nil
    subject.keepNameless(elements, start, finish)
    let location = subject.memory[arrayStart]
    if name.len > 0 and location.label != nil and not location.label.origin.isOwn and location.label.name == name:
      location.label = nil
      if not location.commentOrigin.isOwn:
        location.comment = @[]
        location.commentOrigin = ownOrigin
    a = max(a + 1, b)

proc annotateBanked(subject: Subject, annotation: Annotation, location: MemoryLocation) =
  ## Names what is banked in at the address for the flow that goes there
  ## (issue 0102). An included one is weak: it loses to a banked line or a
  ## code line of the including file at the same address
  ## (`settleAnnotations`), and to a later included one.
  if location.banked != nil and not annotation.origin.wins(location.banked.origin):
    return
  location.banked = newLabel(annotation.name, annotation.origin)
  location.bankedComment = annotation.comment

proc annotate*(subject: Subject, annotation: Annotation) =
  ## Applies one `.flo` annotation line: its label and comment go onto its
  ## address, a code entry becomes a place to start the flow analysis from,
  ## and a data line registers one data area per element.
  ##
  ## Where it meets what an earlier line put there, the origins decide
  ## (`wins`): an included line (issue 0078) is weak, so the including
  ## file's own lines are applied first. Its label and comment only go
  ## where the including file has none, its data line loses its name where
  ## it overlaps an area of the including file and its elements there
  ## (issue 0150), and it replaces an earlier included line.
  let address = annotation.address
  let location = subject.memory[address]
  let origin = annotation.origin
  if annotation.banked:
    subject.annotateBanked(annotation, location)
    return
  if annotation.refers:
    # The including file's own lines come first.
    if address notin subject.refersNames:
      subject.refersNames[address] = annotation.name
    if location.comment.len == 0:
      location.comment = annotation.comment
      location.commentOrigin = origin
    return
  let isDataLine = annotation.lineType != ltCode and
      (annotation.lineType != ltUnknown or annotation.addressEnd != -1)
  # A data line that overlaps areas it doesn't win over loses its name
  # (issue 0150): what is left of it only covers memory.
  var nameless = false
  if isDataLine:
    let finish = subject.dataEnd(annotation)
    if finish != -1:
      nameless = subject.losesTo(origin, address, finish)
      subject.unnameIncludedArrays(origin, address, finish)
  # A comment describes the line's label, so it only goes where that label
  # does.
  let losesName = not origin.wins(location.label) or subject.losesInside(origin, address) or
      origin.givesWay(annotation.name, location.banked)
  let replacesLabel = annotation.name.len > 0 and not nameless and not losesName
  if replacesLabel:
    if location.label != nil and not location.label.origin.isOwn and not location.commentOrigin.isOwn:
      # The earlier included comment described the label this one replaces.
      location.comment = @[]
      location.commentOrigin = ownOrigin
    location.label = newLabel(annotation.name, origin)
  if annotation.comment.len > 0 and not losesName and not nameless and
      (location.comment.len == 0 or origin.wins(location.commentOrigin)):
    # Two own lines on one address, like a block's '{' and its first line,
    # keep both comments.
    if origin.isOwn and location.comment.len > 0 and location.commentOrigin.isOwn:
      location.comment.add annotation.comment
    else:
      location.comment = annotation.comment
    location.commentOrigin = origin
  let lineType = annotation.lineType
  if lineType == ltUnknown and annotation.addressEnd == -1:
    # No type and no size: just a label or comment for an address (issue
    # 0028), which can sit inside an area another line declared, like a
    # high score on the screen.
    if annotation.virtual:
      subject.diagnostics.errors.add "Virtual address " & asHexWord(address) & " needs a type or a range"
    return
  if lineType == ltCode:
    if replacesLabel:
      location.label.codeLine = true
    # Issue 0151: a code line on a data line it doesn't win over loses, as
    # an overlapped data line does, and isn't traced.
    if origin.wins(location.area) or location.area.isPlaceholder:
      subject.codeEntries.add CodeEntry(address: address, source: -1, fallsThrough: false, origin: origin)
    subject.codeLines.incl address
    if annotation.hasParameters or annotation.noReturn:
      # The included lines come last, so they don't replace what the
      # including file says.
      if address notin subject.routines:
        subject.routines[address] = Routine(parameters: annotation.parameters, noReturn: annotation.noReturn)
    return
  let dataType = lineType.dataType
  let size = dataType.sizeInBytes
  var amount = if annotation.addressEnd != -1: (annotation.addressEnd - address) div size
               else: annotation.amount
  if annotation.addressEnd == -1 and annotation.terminator != -1:
    amount = subject.image.countUntil(address, size, annotation.terminator)
    if amount == -1:
      # Issue 0149: an included line describes a binary this run may not
      # load, like an engine's names in an overlay's run, so there it only
      # names the address.
      if not origin.isOwn:
        return
      subject.diagnostics.errors.add "No " & $dataType & " ending in $" & hexDigits(annotation.terminator, 2) & " at " &
          asHexWord(address) & " before memory the image doesn't load"
      return
  if annotation.addressEnd == -1 and annotation.lengthByte:
    if not subject.image.isLoaded(address, 1):
      if not origin.isOwn:
        return
      subject.diagnostics.errors.add "No length byte for " & $dataType & " at " & asHexWord(address) &
          ": memory the image doesn't load"
      return
    amount = 1 + subject.image.byteAt(address)
    if not annotation.virtual and not subject.image.isLoaded(address, min(amount * size, memorySize - address)):
      # Issue 0181: its .ptext would print the length of the loaded part.
      if not origin.isOwn:
        return
      subject.diagnostics.errors.add $dataType & "[lengthbyte] at " & asHexWord(address) & " holds " & $(amount - 1) &
          " elements, past memory the image doesn't load"
      return
  if amount <= 0:
    # Issue 0044: an empty array, or a range too short to hold one element
    # (e.g. $c006-$c007 word: the end is exclusive), is a mistake, not a
    # no-op.
    subject.diagnostics.errors.add "Zero-size " & $dataType & " at " & asHexWord(address)
    return
  if address + amount * size > memorySize:
    let kind = if dataType == dtUnknown: "range" else: $dataType
    subject.diagnostics.errors.add kind & (if annotation.name.len == 0: "" else: " " & annotation.name) & " at " &
        asHexWord(address) & " runs past $ffff"
    return
  var region: ExportRegion = nil
  if annotation.exportFile.len > 0:
    region = subject.exportRegion(annotation.exportFile, address, address + amount * size)
    if region == nil:
      return
  # Issue 0087: an element the image doesn't (fully) load is virtual, so
  # its bytes aren't printed as zeroes.
  var unloaded: seq[string]
  var unloadedStart = -1
  var runIndex = 0
  for i in 0 ..< amount:
    let elementAddress = address + i * size
    let loaded = subject.image.isLoaded(elementAddress, size)
    if not loaded and not annotation.virtual and unloadedStart == -1:
      unloadedStart = elementAddress
    elif loaded and unloadedStart != -1:
      unloaded.add asHexWord(unloadedStart) & "-" & asHexWord(elementAddress)
      unloadedStart = -1
    if subject.losesTo(origin, elementAddress, min(elementAddress + size, memorySize)):
      runIndex = 0
      continue
    let area = newDataArea(elementAddress, dataType, annotation.virtual or not loaded,
        (if nameless: "" else: annotation.name), (if nameless: runIndex else: i), origin, region,
        annotation.terminator, annotation.lengthByte)
    area.plain = annotation.addressEnd != -1 and not annotation.sized and lineType in {ltUnknown, ltByte}
    inc runIndex
    subject.registerArea(area)
    subject.addReturnAddress(subject.codeEntries, area)
  if unloadedStart != -1:
    unloaded.add asHexWord(unloadedStart) & "-" & asHexWord(address + amount * size)
  if unloaded.len > 0 and origin.isOwn:
    subject.diagnostics.warn(address, $dataType & (if annotation.name.len == 0: "" else: " " & annotation.name) &
        ": the image doesn't load " & unloaded.join(", ") & ", printed as virtual")

proc settleAnnotations*(subject: Subject) =
  ## Settles what depends on all the lines, after they are applied. An
  ## included banked name (issue 0102) gives way to the including file's
  ## label of the same name at its address, like a virtual KERNAL jump table
  ## of its own, and to a code line of the including file, which is an
  ## error next to a banked line of its own. A code line of the including
  ## file in an included virtual area, like the KERNAL ROM over the
  ## program's own code, isn't traced (issue 0141).
  for location in subject.memory:
    if location.banked != nil and location.banked.origin.givesWay(location.banked.name, location.label):
      location.banked = nil
      location.bankedComment = @[]
  for entry in subject.codeEntries:
    let location = subject.memory[entry.address]
    if entry.source != -1:
      continue
    let area = location.area
    if entry.origin.isOwn and area.isIncludedData and area.isVirtual and not area.isPlaceholder:
      subject.diagnostics.warn(entry.address, "code entry is in the included virtual area " &
          asHexWord(area.arrayStart) & "-" & asHexWord(subject.endOfArray(area)) & ", not traced")
    if location.banked == nil:
      continue
    if not location.banked.origin.isOwn:
      location.banked = nil
      location.bankedComment = @[]
    else:
      subject.diagnostics.errors.add "Banked " & location.banked.name & " at " & asHexWord(entry.address) &
          " is also a code entry"
