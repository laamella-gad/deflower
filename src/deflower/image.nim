## The bytes a run's files load into the 64K, and which addresses they load
## (issue 0192): fixed once the files are loaded.

import printing

const memorySize* = 0x10000

type
  Image* = object
    ## The 64K memory image: each byte, and whether a file loaded it.
    bytes*: seq[int]
    loaded*: seq[bool]
      ## Memory no file loads is unknown, not zero (issue 0065).

proc newImage*(): Image =
  Image(bytes: newSeq[int](memorySize), loaded: newSeq[bool](memorySize))

proc storeAt*(image: var Image, startAddress: int, bytes: openArray[byte], source: string) =
  ## Copies `bytes`, read from `source`, into memory from `startAddress`
  ## on. Rejects an image that runs past $FFFF (issue 0014).
  assertState(startAddress + bytes.len <= memorySize,
      source & ": " & $bytes.len & " bytes loaded at " & asHexWord(startAddress) & " run past $ffff")
  for i in 0 ..< bytes.len:
    image.bytes[startAddress + i] = int(bytes[i])
    image.loaded[startAddress + i] = true

proc byteAt*(image: Image, address: int): int =
  image.bytes[address]

proc wordAt*(image: Image, address: int): int =
  image.byteAt(address) + 256 * image.byteAt((address + 1) and 0xffff)

proc longAt*(image: Image, address: int): int =
  image.wordAt(address) + 256 * 256 * image.byteAt(address + 2)

proc dwordAt*(image: Image, address: int): int =
  ## Signed, as a Java int: a value from $80000000 on is negative.
  int(cast[int32](uint32(image.wordAt(address) + 256 * 256 * image.wordAt(address + 2))))

proc isLoaded*(image: Image, address: int, size = 1): bool =
  ## True when the image loaded all `size` bytes from `address` on.
  for a in address ..< address + size:
    if a >= memorySize or not image.loaded[a]:
      return false
  true

proc countUntil*(image: Image, start, elementSize, terminator: int): int =
  ## The number of `elementSize`-byte elements from `start` on, up to and
  ## including the first one that holds `terminator` (issue 0068), or -1
  ## when memory the image doesn't load comes first.
  var address = start
  var count = 1
  while image.isLoaded(address, elementSize):
    var value = 0
    for i in countdown(elementSize - 1, 0):
      value = value * 256 + image.byteAt(address + i)
    if value == terminator:
      return count
    address += elementSize
    inc count
  -1
