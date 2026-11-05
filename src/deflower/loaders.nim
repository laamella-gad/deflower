## Loads the files of a run into a Subject: the 64K RAM of a VICE snapshot,
## a .prg at its load address, a .bin at a given one (issue 0083); and reads
## one without a Subject, for the tools that look at a file without a .flo
## file.

import std/[options, os, strutils]
import printing, subject, vicevcf

proc readBytes(path: string): seq[byte] =
  if not fileExists(path):
    raise newException(StateError, "No such file: " & extractFilename(path))
  cast[seq[byte]](readFile(path))

proc kind(name: string): string =
  name.toLowerAscii.splitFile.ext

proc isSnapshot*(name: string): bool =
  name.kind == ".vsf"

proc imageFile*(name: string): ImageFile =
  ## A file without options.
  ImageFile(name: name, address: -1, offset: -1, size: -1, bank: -1, chip: ctDefault)

proc imageProblem*(image: ImageFile, loaded: bool): string =
  ## What is wrong with loading this file with these options, or "": a .vsf
  ## as it is and only as the main file, a .prg at its own address or the
  ## 'at' one, a .bin 'at' an address, a .crt with bank and chip, 'from' and
  ## 'size' picking a part of it. `loaded` for a file loaded on top of the
  ## main one.
  let kind = image.name.kind
  if kind notin [".vsf", ".prg", ".bin", ".crt"]:
    "can't load " & image.name & ": not a .vsf, .prg, .bin or .crt file"
  elif kind == ".vsf" and loaded:
    "can't load a snapshot on top, only on the deflower line"
  elif kind == ".vsf" and (image.address != -1 or image.offset != -1 or image.size != -1 or image.bank != -1 or image.chip != ctDefault):
    "a .vsf takes no at, from or size"
  elif kind != ".crt" and (image.bank != -1 or image.chip != ctDefault):
    "bank, roml and romh are for a .crt, not a " & kind
  elif kind == ".bin" and image.address == -1:
    image.name & " needs at <address>: a .bin has no load address"
  elif kind == ".prg" and (image.offset != -1 or image.size != -1):
    "from and size are for a .bin, not a .prg"
  elif image.address > 0xffff:
    "at $" & hex(image.address) & " is past $ffff"
  elif image.size == 0:
    "size 0 loads nothing"
  else:
    ""

proc loadAddress*(prg: openArray[byte]): int =
  int(prg[0]) or int(prg[1]) shl 8

type
  CrtChip = object
    chipType: int
    bank: int
    loadAddress: int
    romSize: int
    data: seq[byte]

proc readCrt(name: string, bytes: seq[byte]): seq[CrtChip] =
  if bytes.len < 0x40:
    raise newException(StateError, name & " is not a valid CRT file: too short")
  const signature = "C64 CARTRIDGE   "
  for i in 0 ..< 16:
    if bytes[i] != byte(signature[i]):
      raise newException(StateError, name & " is not a valid CRT file: wrong signature")
  let headerLength = int(bytes[16]) shl 24 or int(bytes[17]) shl 16 or int(bytes[18]) shl 8 or int(bytes[19])
  if headerLength < 0x40 or headerLength > bytes.len:
    raise newException(StateError, name & " has an invalid CRT header length: " & $headerLength)
  var pos = headerLength
  while pos < bytes.len:
    if pos + 16 > bytes.len:
      raise newException(StateError, name & " has a truncated CHIP packet header at offset $" & hex(pos))
    const chipSig = "CHIP"
    for i in 0 ..< 4:
      if bytes[pos + i] != byte(chipSig[i]):
        raise newException(StateError, name & " has an invalid CHIP signature at offset $" & hex(pos))
    let packetLength = int(bytes[pos + 4]) shl 24 or int(bytes[pos + 5]) shl 16 or
        int(bytes[pos + 6]) shl 8 or int(bytes[pos + 7])
    let chipType = int(bytes[pos + 8]) shl 8 or int(bytes[pos + 9])
    let bank = int(bytes[pos + 10]) shl 8 or int(bytes[pos + 11])
    let loadAddress = int(bytes[pos + 12]) shl 8 or int(bytes[pos + 13])
    let romSize = int(bytes[pos + 14]) shl 8 or int(bytes[pos + 15])
    if packetLength < 16 + romSize or pos + 16 + romSize > bytes.len:
      raise newException(StateError, name & " has a truncated CHIP payload at offset $" & hex(pos))
    let data = bytes[pos + 16 ..< pos + 16 + romSize]
    result.add CrtChip(chipType: chipType, bank: bank, loadAddress: loadAddress, romSize: romSize, data: data)
    pos += (if packetLength >= 16 + romSize: packetLength else: 16 + romSize)
  if result.len == 0:
    raise newException(StateError, name & " has no CHIP packets")

proc crtBytes(name: string, bytes: seq[byte], image: ImageFile): tuple[address: int, bytes: seq[byte]] =
  let chips = readCrt(name, bytes)
  let targetBank = if image.bank == -1: 0 else: image.bank
  var bankChips: seq[CrtChip]
  for chip in chips:
    if chip.bank == targetBank:
      bankChips.add chip
  if bankChips.len == 0:
    raise newException(StateError, name & " has no bank " & $targetBank)

  var selectedPayload: seq[byte]
  var selectedAddress: int

  case image.chip
  of ctRoml:
    var found = false
    for chip in bankChips:
      if chip.loadAddress in 0x8000 .. 0x9fff:
        if chip.romSize > 0x2000:
          selectedPayload = chip.data[0 ..< 0x2000]
        else:
          selectedPayload = chip.data
        selectedAddress = chip.loadAddress
        found = true
        break
    if not found:
      raise newException(StateError, name & " bank " & $targetBank & " has no roml chip")
  of ctRomh:
    var found = false
    for chip in bankChips:
      if chip.loadAddress in 0xa000 .. 0xbfff or chip.loadAddress in 0xe000 .. 0xffff:
        selectedPayload = chip.data
        selectedAddress = chip.loadAddress
        found = true
        break
    if not found:
      for chip in bankChips:
        if chip.loadAddress in 0x8000 .. 0x9fff and chip.romSize >= 0x4000:
          selectedPayload = chip.data[0x2000 ..< min(chip.data.len, 0x4000)]
          selectedAddress = 0xa000
          found = true
          break
    if not found:
      raise newException(StateError, name & " bank " & $targetBank & " has no romh chip")
  of ctDefault:
    if bankChips.len == 1:
      selectedPayload = bankChips[0].data
      selectedAddress = bankChips[0].loadAddress
    else:
      var pickIndex = -1
      if image.address != -1 and (image.address in 0xa000 .. 0xbfff or image.address in 0xe000 .. 0xffff):
        for i, chip in bankChips:
          if chip.loadAddress in 0xa000 .. 0xbfff or chip.loadAddress in 0xe000 .. 0xffff:
            pickIndex = i
            break
      if pickIndex == -1:
        for i, chip in bankChips:
          if chip.loadAddress in 0x8000 .. 0x9fff:
            pickIndex = i
            break
      if pickIndex == -1:
        pickIndex = 0
      selectedPayload = bankChips[pickIndex].data
      selectedAddress = bankChips[pickIndex].loadAddress

  let address = if image.address == -1: selectedAddress else: image.address
  let offset = max(image.offset, 0)
  let size = if image.size == -1: selectedPayload.len - offset else: image.size
  if offset > selectedPayload.len or offset + size > selectedPayload.len:
    raise newException(StateError, name & " has $" & hex(selectedPayload.len) & " bytes, too few for from $" &
        hex(offset) & " size $" & hex(size))
  (address, selectedPayload[offset ..< offset + size])

proc imageBytes*(path: string, image: ImageFile): tuple[address: int, bytes: seq[byte]] =
  ## Where a .prg, .bin or .crt file loads, and the bytes it loads there. Raises a
  ## StateError when the file is too short for that.
  let bytes = readBytes(path)
  let name = image.name
  if name.kind == ".bin":
    let offset = max(image.offset, 0)
    let size = if image.size == -1: bytes.len - offset else: image.size
    if offset > bytes.len or offset + size > bytes.len:
      raise newException(StateError, name & " has $" & hex(bytes.len) & " bytes, too few for from $" & hex(offset) &
          " size $" & hex(size))
    (image.address, bytes[offset ..< offset + size])
  elif name.kind == ".crt":
    crtBytes(name, bytes, image)
  else:
    if bytes.len < 2:
      raise newException(StateError, name & " has no load address.")
    ((if image.address == -1: loadAddress(bytes) else: image.address), bytes[2 .. ^1])

proc readSnapshot*(c64File: string): ViceVcfFile =
  ## Reads the snapshot, with the modules Deflower knows: memory, CPU,
  ## VIC-II and CIAs.
  result = readVcf(readBytes(c64File))
  if result.header.machineName notin ["C64", "C64SC"]:
    raise newException(ArgumentError, "Only C64 dumps supported.")

proc memory*(file: ViceVcfFile): Module =
  let module = file.module("C64MEM", mkC64Mem)
  if module.isNone:
    raise newException(ArgumentError, "No C64MEM found.")
  module.get

proc loadImage*(path: string, image: ImageFile, subject: Subject) =
  ## Loads the file at `path`, which `image` names, into the subject's
  ## memory.
  if image.name.isSnapshot:
    subject.storeAt(0, readSnapshot(path).memory.ram, image.name)
  else:
    let (address, bytes) = imageBytes(path, image)
    subject.storeAt(address, bytes, image.name)

proc readMemoryImage*(file: string, image: ImageFile): seq[int] =
  ## The 64K the file loads with the options of `image`, as values 0-255,
  ## with -1 for memory it doesn't load. Bytes past $ffff are dropped. Raises
  ## an ArgumentError when the file is missing or the options don't fit it.
  let problem = imageProblem(image, false)
  if problem.len > 0:
    raise newException(ArgumentError, problem)
  result = newSeq[int](0x10000)
  try:
    if image.name.isSnapshot:
      let ram = readSnapshot(file).memory.ram
      for i in 0 ..< result.len:
        result[i] = int(ram[i])
      return
    for i in 0 ..< result.len:
      result[i] = -1
    let (address, bytes) = imageBytes(file, image)
    for i in 0 ..< min(bytes.len, 0x10000 - address):
      result[address + i] = int(bytes[i])
  except StateError as e:
    raise newException(ArgumentError, e.msg)

proc readMemoryImage*(file: string): seq[int] =
  ## The 64K a .vsf or .prg file loads.
  readMemoryImage(file, imageFile(extractFilename(file)))
