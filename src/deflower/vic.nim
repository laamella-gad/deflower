## The VIC-II registers of a snapshot read as what they mean, for `--init`'s
## video comments and the named register dump (issue 0130).

import std/strutils
import printing

const
  modeNames* = ["text", "multicolor text", "bitmap", "multicolor bitmap",
      "extended color text", "invalid", "invalid", "invalid"]
  colourNames = ["black", "white", "red", "cyan", "purple", "green", "blue", "yellow",
      "orange", "brown", "light red", "dark grey", "grey", "light green", "light blue", "light grey"]
  usedRegisters* = 0x2f
    ## The registers from $d02f on are unused.
  interruptNames = ["raster", "sprite-background collision", "sprite-sprite collision", "light pen"]

proc h(value, digits: int): string = hexDigits(value, digits)

proc colourName*(value: int): string = colourNames[value and 15]

proc vicBank*(portA, directionA: int): int =
  ## The VIC bank number (0-3) CIA2's port A selects; an input bit reads 1.
  3 - ((portA or not directionA) and 3)

proc mode*(r: openArray[int]): int =
  ## The index into `modeNames`: ECM, BMM and MCM.
  (r[0x11] shr 4 and 2) or (r[0x16] shr 4 and 1) or (r[0x11] shr 4 and 4)

proc bitmap*(r: openArray[int]): bool = (r[0x11] and 0x20) != 0

proc displayOn*(r: openArray[int]): bool = (r[0x11] and 0x10) != 0

proc screenAddress*(r: openArray[int], bank: int): int = bank * 0x4000 + (r[0x18] shr 4) * 0x400

proc bitmapAddress*(r: openArray[int], bank: int): int = bank * 0x4000 + (r[0x18] and 8) * 0x400

proc charsetAddress*(r: openArray[int], bank: int): int = bank * 0x4000 + (r[0x18] and 0xe) * 0x400

proc charsetInRom*(r: openArray[int], bank: int): bool =
  ## Banks 0 and 2 see the character ROM at $1000-$1fff.
  let offset = (r[0x18] and 0xe) * 0x400
  (bank and 1) == 0 and (offset == 0x1000 or offset == 0x1800)

proc rasterLine*(r: openArray[int]): int = r[0x12] or (r[0x11] and 0x80) shl 1

proc interruptSources*(mask: int): seq[string] =
  for i in 0 ..< interruptNames.len:
    if (mask and 1 shl i) != 0:
      result.add interruptNames[i]

proc sprites*(value: int): string =
  ## The sprites whose bit is set, like "0, 2", or "none".
  var on: seq[string]
  for i in 0 ..< 8:
    if (value and 1 shl i) != 0:
      on.add $i
  if on.len == 0: "none" else: on.join(", ")

proc memoryText*(r: openArray[int], bank: int, known: bool): string =
  ## $d018's addresses: absolute when the bank is known, else in the bank.
  proc address(value: int): string =
    if known: "$" & h(value, 4) else: "bank + $" & h(value, 4)
  let b = if known: bank else: 0
  result = "screen " & address(screenAddress(r, b))
  if bitmap(r):
    result.add ", bitmap " & address(bitmapAddress(r, b))
  else:
    result.add ", charset " & address(charsetAddress(r, b)) & (if known and charsetInRom(r, b): " (ROM)" else: "")

proc describe(r: openArray[int], register, bank: int, known: bool): string =
  let value = r[register]
  case register
  of 0x00 .. 0x0f: "sprite " & $(register div 2) & (if register mod 2 == 0: " x" else: " y")
  of 0x10: "sprite x bit 8: " & sprites(value)
  of 0x11:
    "control 1: " & modeNames[mode(r)] & ", display " & (if displayOn(r): "on" else: "off") & ", " &
        (if (value and 8) != 0: "25" else: "24") & " rows, y scroll " & $(value and 7)
  of 0x12: "raster: line $" & h(rasterLine(r), 3)
  of 0x13: "light pen x"
  of 0x14: "light pen y"
  of 0x15: "sprites on: " & sprites(value)
  of 0x16:
    "control 2: " & (if (value and 0x10) != 0: "multicolor, " else: "") &
        (if (value and 8) != 0: "40" else: "38") & " columns, x scroll " & $(value and 7)
  of 0x17: "sprites expanded y: " & sprites(value)
  of 0x18: "memory: " & memoryText(r, bank, known)
  of 0x19:
    let sources = interruptSources(value)
    "interrupt flags: " & (if sources.len == 0: "none" else: sources.join(", "))
  of 0x1a:
    let sources = interruptSources(value)
    "interrupt enable: " & (if sources.len == 0: "none" else: sources.join(", "))
  of 0x1b: "sprites behind the background: " & sprites(value)
  of 0x1c: "sprites multicolor: " & sprites(value)
  of 0x1d: "sprites expanded x: " & sprites(value)
  of 0x1e: "sprite-sprite collisions: " & sprites(value)
  of 0x1f: "sprite-background collisions: " & sprites(value)
  else:
    let name = case register
      of 0x20: "border colour"
      of 0x21 .. 0x24: "background colour " & $(register - 0x21)
      of 0x25, 0x26: "sprite multicolor " & $(register - 0x25)
      else: "sprite " & $(register - 0x27) & " colour"
    name & ": " & colourName(value)

proc registerLines*(r: openArray[int], bank: int, known: bool): seq[string] =
  ## One line per used register: address, value, name and what it says.
  ## Without `known`, the addresses `$d018` selects are given in the bank.
  for register in 0 ..< usedRegisters:
    result.add "$" & h(0xd000 + register, 4) & " $" & h(r[register], 2) & " " & describe(r, register, bank, known)
