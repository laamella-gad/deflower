## Writes and reads .crt cartridge images for the tests, without Deflower's
## loader: a 64-byte header, then a CHIP packet per chip.

import std/[algorithm, strutils]
import mpu6502

type TestChip* = tuple[bank, address: int, bytes: seq[byte]]

proc addBigEndian(bytes: var seq[byte], value, count: int) =
  for i in countdown(count - 1, 0):
    bytes.add byte((value shr (8 * i)) and 0xff)

proc crtFile*(hardware, exrom, game: int, title: string, chips: seq[TestChip]): seq[byte] =
  for c in "C64 CARTRIDGE   ":
    result.add byte(c)
  result.addBigEndian(0x40, 4)
  result.addBigEndian(0x0100, 2)
  result.addBigEndian(hardware, 2)
  result.add [byte(exrom), byte(game)]
  result.setLen(0x20)
  for c in title:
    result.add byte(c)
  result.setLen(0x40)
  for chip in chips:
    for c in "CHIP":
      result.add byte(c)
    result.addBigEndian(16 + chip.bytes.len, 4)
    result.addBigEndian(0, 2)
    result.addBigEndian(chip.bank, 2)
    result.addBigEndian(chip.address, 2)
    result.addBigEndian(chip.bytes.len, 2)
    result.add chip.bytes

proc crtFile*(source: string): seq[byte] =
  ## A normal 16K cartridge from 64tass source: each segment is a chip, in
  ## bank 0 or the bank of the last "; bank <n>" line before it.
  var chips: seq[TestChip]
  var bank = 0
  var part = ""
  proc flush() =
    for segment in assemble(part):
      chips.add (bank, segment.loadAddress, segment.data)
    part = ""
  for line in source.splitLines:
    if line.startsWith("; bank "):
      flush()
      bank = parseInt(line["; bank ".len .. ^1].strip)
    else:
      part.add line & "\n"
  flush()
  crtFile(0, 0, 0, "TEST", chips)

proc bigEndian(bytes: seq[byte], at, count: int): int =
  for i in at ..< at + count:
    result = result shl 8 or int(bytes[i])

proc crtBank*(bytes: seq[byte], bank, offset, size: int): tuple[address: int, bytes: seq[byte]] =
  ## The chips of the bank joined by address, from `offset`, `size` bytes
  ## (-1 for all), and the address of the first one.
  var chips: seq[TestChip]
  var position = 0x40
  while position + 16 <= bytes.len:
    let length = bigEndian(bytes, position + 14, 2)
    if bigEndian(bytes, position + 10, 2) == bank:
      chips.add (bank, bigEndian(bytes, position + 12, 2), bytes[position + 16 ..< position + 16 + length])
    position += 16 + length
  chips.sort(proc (a, b: TestChip): int = cmp(a.address, b.address))
  var joined: seq[byte]
  var address = -1
  for chip in chips:
    if address == -1 and joined.len + chip.bytes.len > offset:
      address = chip.address + offset - joined.len
    joined.add chip.bytes
  (address, joined[offset ..< (if size == -1: joined.len else: offset + size)])
