## `--info <file.vsf>`: what a VICE snapshot holds, read as it is, without
## writing a .flo skeleton (issue 0132).

import std/[options, os, strutils]
import printing, loaders, vic, vicevcf

type Banking* = object
  ## What the processor port at $01 banks in.
  basic*, kernal*, io*, characterRom*: bool

proc banking*(cpuData, cpuDir: int): Banking =
  ## An input bit of the port reads 1.
  let port = (cpuData or not cpuDir) and 7
  let loram = (port and 1) != 0
  let hiram = (port and 2) != 0
  let charen = (port and 4) != 0
  Banking(basic: loram and hiram, kernal: hiram, io: (loram or hiram) and charen,
      characterRom: (loram or hiram) and not charen)

proc `$`*(b: Banking): string =
  "BASIC " & (if b.basic: "in" else: "out") & ", KERNAL " & (if b.kernal: "in" else: "out") & ", " &
      (if b.io: "I/O in" elif b.characterRom: "character ROM in" else: "I/O out")

proc h(value, digits: int): string = hexDigits(value, digits)

proc flags(status: int): string =
  ## The status register as NV-BDIZC, a set flag in capitals.
  const names = "nv-bdizc"
  for i in 0 ..< 8:
    let bit = 7 - i
    result.add (if names[i] != '-' and (status and 1 shl bit) != 0: names[i].toUpperAscii else: names[i])

proc ciaLine(name: string, cia: Module): string =
  const sources = ["timer A", "timer B", "TOD alarm", "serial port", "FLAG line"]
  var on: seq[string]
  for i in 0 ..< sources.len:
    if (cia.interruptMask and 1 shl i) != 0:
      on.add sources[i]
  name & ": port A $" & h(cia.portA, 2) & " (direction $" & h(cia.directionA, 2) & "), port B $" &
      h(cia.portB, 2) & " (direction $" & h(cia.directionB, 2) & "), " &
      (if name == "CIA1": "IRQ" else: "NMI") & " sources: " & (if on.len == 0: "none" else: on.join(", "))

proc info*(file: string): seq[string] =
  ## The summary of a snapshot: header, CPU, banking, VIC, CIAs, and the
  ## modules Deflower doesn't read.
  let snapshot = readSnapshot(file)
  let header = snapshot.header
  result.add extractFilename(file) & ": VICE snapshot of a " & header.machineName & ", format " &
      $header.version.major & "." & $header.version.minor & ", " &
      (if header.viceVersion.len == 0: "VICE version unknown" else: "VICE " & header.viceVersion)
  var read, unread: seq[string]
  for module in snapshot.modules:
    let text = module.moduleType & " " & $module.version.major & "." & $module.version.minor
    if module.kind == mkUnhandled: unread.add text else: read.add text
  let cpu = snapshot.module("MAINCPU", mkMainCpu)
  if cpu.isSome:
    let c = cpu.get
    result.add "CPU: PC $" & h(c.pc, 4) & " A $" & h(c.a, 2) & " X $" & h(c.x, 2) & " Y $" & h(c.y, 2) &
        " SP $" & h(c.sp, 2) & " P $" & h(c.status, 2) & " " & flags(c.status)
  let memory = snapshot.module("C64MEM", mkC64Mem)
  if memory.isSome:
    let m = memory.get
    result.add "memory: $00 = $" & h(m.cpuDir, 2) & ", $01 = $" & h(m.cpuData, 2) & ": " &
        $banking(m.cpuData, m.cpuDir) & "; EXROM " & $m.exrom & ", GAME " & $m.game
  let vicModule = snapshot.module("VIC-II", mkVicII)
  let cia2 = snapshot.module("CIA2", mkCia)
  if vicModule.isSome:
    let r = vicModule.get.registers
    var line = "VIC: "
    var bank = 0
    if cia2.isSome:
      bank = vicBank(cia2.get.portA, cia2.get.directionA)
      line.add "bank " & $bank & " ($" & h(bank * 0x4000, 4) & "-$" & h(bank * 0x4000 + 0x3fff, 4) & "), "
    line.add modeNames[mode(r)] & ", "
    line.add memoryText(r, bank, cia2.isSome) & ", display " & (if displayOn(r): "on" else: "off") &
        ", border " & colourName(r[0x20]) & ", background " & colourName(r[0x21]) & ", sprites on: " & sprites(r[0x15])
    let sources = interruptSources(r[0x1a])
    line.add ", interrupts: " & (if sources.len == 0: "none"
        else: sources.join(", ").replace("raster", "raster at line $" & h(rasterLine(r), 3)))
    result.add line
  else:
    result.add "VIC: unknown, only VIC-II 1.3 is read"
  for name in ["CIA1", "CIA2"]:
    let cia = snapshot.module(name, mkCia)
    if cia.isSome:
      result.add ciaLine(name, cia.get)
  result.add "read: " & read.join(", ")
  result.add "not read: " & (if unread.len == 0: "none" else: unread.join(", "))
