## Loads the files of a run into an Image: the 64K RAM of a VICE snapshot,
## a .prg at its load address, a .bin at a given one (issue 0083), a bank of
## a .crt cartridge image at its chips' address (issue 0134); and reads
## one without a run, for the tools that look at a file without a .flo
## file.

import std/[algorithm, options, os, strutils]
import image, printing, vicevcf

type
  ImageFile* = object
    ## A file to load into memory, as a 'deflower' or 'load' line gives it
    ## (issue 0083): a .vsf, a .prg, a .bin or a .crt (issue 0134). -1 for
    ## an option not given.
    name*: string
      ## Relative to the .flo file's directory.
    bank*: int
      ## 'bank': the bank of a .crt to load; bank 0 otherwise.
    address*: int
      ## 'at': where it loads; a .prg's or .crt chip's own load address
      ## otherwise.
    offset*: int
      ## 'from': the first byte of a .bin or .crt bank to load, as an offset;
      ## for a .prg, as an address of its own memory (issue 0147).
    size*: int
      ## 'size': how many bytes of the file to load.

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
  ImageFile(name: name, bank: -1, address: -1, offset: -1, size: -1)

proc imageProblem*(image: ImageFile, loaded: bool): string =
  ## What is wrong with loading this file with these options, or "": a .vsf
  ## as it is and only as the main file, a .prg at its own address or the
  ## 'at' one, a .bin 'at' an address, a .crt by bank, 'from' and 'size'
  ## picking a part of a .prg, a .bin or a bank. `loaded` for a file loaded on top
  ## of the main one.
  let kind = image.name.kind
  if kind notin [".vsf", ".prg", ".bin", ".crt"]:
    "can't load " & image.name & ": not a .vsf, .prg, .bin or .crt file"
  elif kind == ".vsf" and loaded:
    "can't load a snapshot on top, only on the deflower line"
  elif kind == ".vsf" and (image.bank != -1 or image.address != -1 or image.offset != -1 or image.size != -1):
    "a .vsf takes no bank, at, from or size"
  elif kind != ".crt" and image.bank != -1:
    "bank is for a .crt, not a " & kind
  elif kind == ".bin" and image.address == -1:
    image.name & " needs at <address>: a .bin has no load address"
  elif image.address > 0xffff:
    "at $" & hex(image.address) & " is past $ffff"
  elif image.size == 0:
    "size 0 loads nothing"
  else:
    ""

proc loadAddress*(prg: openArray[byte]): int =
  int(prg[0]) or int(prg[1]) shl 8

type
  Chip* = object
    ## A CHIP packet of a .crt file: a ROM (or RAM, flash) of one bank.
    kind*: int
      ## 0 ROM, 1 RAM, 2 flash ROM, 3 EEPROM.
    bank*: int
    address*: int
    bytes*: seq[byte]

  Cartridge* = object
    ## A .crt file: the header, then the chips in file order.
    title*: string
    hardware*: int
      ## The hardware type: 0 normal, 5 Ocean, 19 Magic Desk, 32 EasyFlash...
    exrom*, game*: int
      ## The lines at power-on: 0 active, 1 inactive.
    chips*: seq[Chip]

const
  cartridgeSignature = "C64 CARTRIDGE   "
  chipSignature = "CHIP"

proc bigEndian(bytes: seq[byte], at, count: int): int =
  for i in at ..< at + count:
    result = result shl 8 or int(bytes[i])

proc hasText(bytes: seq[byte], at: int, text: string): bool =
  if at + text.len > bytes.len:
    return false
  for i, c in text:
    if bytes[at + i] != byte(c):
      return false
  true

proc readCartridge*(path: string): Cartridge =
  ## Reads a .crt file. Raises a StateError when it isn't one or is cut
  ## short.
  let bytes = readBytes(path)
  let name = extractFilename(path)
  if not bytes.hasText(0, cartridgeSignature) or bytes.len < 0x40:
    raise newException(StateError, name & " is not a C64 cartridge image")
  result.hardware = bigEndian(bytes, 0x16, 2)
  result.exrom = int(bytes[0x18])
  result.game = int(bytes[0x19])
  for i in 0x20 ..< 0x40:
    if bytes[i] == 0:
      break
    result.title.add char(bytes[i])
  # Some files give $20 as the header's length, which is $40 all the same.
  var position = max(bigEndian(bytes, 0x10, 4), 0x40)
  # A few bytes of padding after the last chip are no chip.
  while position + 16 <= bytes.len:
    if not bytes.hasText(position, chipSignature):
      raise newException(StateError, name & " has no CHIP packet at offset $" & hex(position))
    let size = bigEndian(bytes, position + 14, 2)
    let start = position + 16
    if start + size > bytes.len:
      raise newException(StateError, name & " is cut short in the CHIP packet at offset $" & hex(position))
    result.chips.add Chip(kind: bigEndian(bytes, position + 8, 2), bank: bigEndian(bytes, position + 10, 2),
        address: bigEndian(bytes, position + 12, 2), bytes: bytes[start ..< start + size])
    position = max(position + bigEndian(bytes, position + 4, 4), start + size)

proc bankChips*(cartridge: Cartridge, bank: int): seq[Chip] =
  ## The chips of the bank, by address.
  for chip in cartridge.chips:
    if chip.bank == bank and chip.bytes.len > 0:
      result.add chip
  result.sort(proc (a, b: Chip): int = cmp(a.address, b.address))

proc crtBytes(path: string, image: ImageFile): tuple[address: int, bytes: seq[byte]] =
  ## The bank's chips, joined by address, as one block; `from` and `size`
  ## pick a part of it, which loads where its first byte's chip puts it, or
  ## 'at'. A part across chips that don't join up is an error.
  let name = image.name
  let bank = max(image.bank, 0)
  let chips = readCartridge(path).bankChips(bank)
  if chips.len == 0:
    raise newException(StateError, name & " has no bank " & $bank)
  var joined: seq[byte]
  var starts: seq[int]
  for chip in chips:
    starts.add joined.len
    joined.add chip.bytes
  let offset = max(image.offset, 0)
  let size = if image.size == -1: joined.len - offset else: image.size
  if size <= 0 or offset + size > joined.len:
    raise newException(StateError, name & " bank " & $bank & " has $" & hex(joined.len) &
        " bytes, too few for from $" & hex(offset) & " size $" & hex(size))
  var first = 0
  while starts[first] + chips[first].bytes.len <= offset:
    inc first
  var last = first
  while starts[last] + chips[last].bytes.len < offset + size:
    let chip = chips[last]
    let next = chips[last + 1]
    if chip.address + chip.bytes.len != next.address:
      raise newException(StateError, name & " bank " & $bank & " has chips at $" & hex(chip.address) & "-$" &
          hex(chip.address + chip.bytes.len) & " and $" & hex(next.address) & "-$" &
          hex(next.address + next.bytes.len) & ", which don't join: pick one with from and size")
    inc last
  let address = if image.address == -1: chips[first].address + offset - starts[first] else: image.address
  (address, joined[offset ..< offset + size])

proc imageBytes*(path: string, image: ImageFile): tuple[address: int, bytes: seq[byte]] =
  ## Where a .prg, .bin or .crt file loads, and the bytes it loads there.
  ## Raises a StateError when the file is too short for that.
  if image.name.kind == ".crt":
    return crtBytes(path, image)
  let bytes = readBytes(path)
  let name = image.name
  if name.kind == ".bin":
    let offset = max(image.offset, 0)
    let size = if image.size == -1: bytes.len - offset else: image.size
    if offset > bytes.len or offset + size > bytes.len:
      raise newException(StateError, name & " has $" & hex(bytes.len) & " bytes, too few for from $" & hex(offset) &
          " size $" & hex(size))
    (image.address, bytes[offset ..< offset + size])
  else:
    if bytes.len < 2:
      raise newException(StateError, name & " has no load address.")
    # 'from' is an address of the .prg's own memory, 'at' where the part
    # loads instead (issue 0147).
    let load = loadAddress(bytes)
    let first = if image.offset == -1: load else: image.offset
    let start = first - load
    let size = if image.size == -1: bytes.len - 2 - start else: image.size
    if (image.offset != -1 or image.size != -1) and (start < 0 or size <= 0 or start + size > bytes.len - 2):
      raise newException(StateError, name & " loads $" & hex(load) & "-$" & hex(load + bytes.len - 2) &
          ", which doesn't hold from $" & hex(first) &
          (if image.size == -1: "" else: " size $" & hex(image.size)))
    ((if image.address != -1: image.address else: first), bytes[2 + start ..< 2 + start + size])

proc readSnapshot*(c64File: string): ViceVcfFile =
  ## Reads the snapshot, with the modules Deflower knows: memory, CPU,
  ## VIC-II and CIAs.
  try:
    result = readVcf(readBytes(c64File))
  except VcfError as e:
    raise newException(StateError, extractFilename(c64File) & ": " & e.msg)
  if result.header.machineName notin ["C64", "C64SC"]:
    raise newException(StateError, extractFilename(c64File) & ": only C64 snapshots are supported")

proc memory*(file: ViceVcfFile): Module =
  let module = file.module("C64MEM", mkC64Mem)
  if module.isNone:
    raise newException(ArgumentError, "No C64MEM found.")
  module.get

proc loadImage*(path: string, image: ImageFile, memory: var Image) =
  ## Loads the file at `path`, which `image` names, into `memory`.
  if image.name.isSnapshot:
    memory.storeAt(0, readSnapshot(path).memory.ram, image.name)
  else:
    let (address, bytes) = imageBytes(path, image)
    memory.storeAt(address, bytes, image.name)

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
  ## The 64K a .vsf, .prg or .crt file loads.
  readMemoryImage(file, imageFile(extractFilename(file)))
