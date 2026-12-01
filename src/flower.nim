## The flower command: runs a program's code and writes the memory after it
## as a 64K dump. `--help` and README.md describe its arguments.

import std/[algorithm, options, os, strutils, tables]
import mpu6502
import deflower/[initializer, look, loaders, printing, vicevcf]
import flower/machine

const
  help = staticRead("flower/help.txt")
  defaultLimit = 100_000_000

type Arguments = object
  file: string
  image: ImageFile
  start: int
  until: seq[int]
  limit: int
  output: string

proc printUsage() =
  printErr("Usage: flower <file> [--bank <n>] [--at <address>] [--from <offset>] [--size <n>]")
  printErr("              [--run <address>] [--until <address> ..] [--limit <n>] [-o <file.bin>]")
  printErr("       flower --help")

proc parseArguments(args: seq[string]): Arguments =
  ## The arguments; raises an ArgumentError when they are wrong.
  result = Arguments(start: -1, limit: defaultLimit)
  var options = initTable[string, int]()
  var i = 0
  while i < args.len:
    let arg = args[i]
    if arg.startsWith("-"):
      if i + 1 >= args.len:
        raise newException(ArgumentError, "No value for " & arg)
      let value = args[i + 1]
      if arg == "-o":
        result.output = value
      elif arg in ["--bank", "--at", "--from", "--size", "--run", "--until", "--limit"]:
        var n: int
        try:
          n = number(value)
        except ValueError:
          raise newException(ArgumentError, "Not a number for " & arg & ": " & value)
        if arg == "--until":
          result.until.add n
        else:
          options[arg] = n
      else:
        raise newException(ArgumentError, "Unknown flag: " & arg)
      i += 2
    elif result.file.len == 0:
      result.file = arg
      inc i
    else:
      raise newException(ArgumentError, "One file only: " & arg)
  if result.file.len == 0:
    raise newException(ArgumentError, "No file")
  result.image = imageFile(extractFilename(result.file))
  result.image.bank = options.getOrDefault("--bank", -1)
  result.image.address = options.getOrDefault("--at", -1)
  result.image.offset = options.getOrDefault("--from", -1)
  result.image.size = options.getOrDefault("--size", -1)
  result.start = options.getOrDefault("--run", -1)
  result.limit = options.getOrDefault("--limit", defaultLimit)
  if result.limit <= 0:
    raise newException(ArgumentError, "--limit must be above 0")
  for address in result.until & @[result.start]:
    if address > 0xffff:
      raise newException(ArgumentError, "Past $ffff: $" & hex(address))
  if result.output.len == 0:
    let (dir, name, _) = splitFile(result.file)
    result.output = dir / name & "_run.bin"

proc load(m: Machine, a: var Arguments) =
  ## Loads the file into the machine and sets where it starts: a snapshot's
  ## registers, I/O and port; else the port at $37 and, without --run, the
  ## SYS of a BASIC stub at the load address.
  let memory = readMemoryImage(a.file, a.image)
  for i in 0 ..< 0x10000:
    m.ram[i] = max(memory[i], 0)
  if a.image.name.isSnapshot:
    let snapshot = readSnapshot(a.file)
    let mem = snapshot.memory
    m.ram[0] = mem.cpuDir
    m.ram[1] = mem.cpuData
    let cpu = snapshot.module("MAINCPU", mkMainCpu)
    if cpu.isSome:
      m.cpu.a = cpu.get.a
      m.cpu.x = cpu.get.x
      m.cpu.y = cpu.get.y
      m.cpu.sp = cpu.get.sp
      m.cpu.flags = cpu.get.status or flagUnused
      m.cpu.pc = cpu.get.pc
    let vic = snapshot.module("VIC-II", mkVicII)
    if vic.isSome:
      for i in 0 ..< 0x40:
        m.io[i] = vic.get.registers[i]
      for i, b in vic.get.colourRam:
        m.io[0x800 + i] = int(b)
    if a.start >= 0:
      m.cpu.pc = a.start
    elif cpu.isNone:
      raise newException(ArgumentError, a.image.name & " has no CPU registers; give --run <address>")
    else:
      a.start = m.cpu.pc
    return
  if memory[0] < 0:
    m.ram[0] = 0x2f
  if memory[1] < 0:
    m.ram[1] = 0x37
  if a.start < 0:
    var first = 0
    while first < 0x10000 and memory[first] < 0:
      inc first
    a.start = if first < 0x10000: firstSys(memory, first) else: -1
    if a.start < 0:
      raise newException(ArgumentError, "No SYS in the first BASIC line of " & a.image.name & "; give --run <address>")
  m.startFromSys(a.start)

proc ranges(marks: seq[bool]): seq[(int, int)] =
  ## The runs of marked addresses, end exclusive.
  var i = 0
  while i < marks.len:
    if marks[i]:
      let start = i
      while i < marks.len and marks[i]:
        inc i
      result.add (start, i)
    else:
      inc i

proc rangeText(ranges: seq[(int, int)]): string =
  var parts: seq[string]
  for (start, finish) in ranges:
    parts.add "$" & hexDigits(start, 4) & "-$" & hexDigits(finish, 4)
  if parts.len == 0: "none" else: parts.join(", ")

func isColourRam(address: int): bool = address in 0xd800 .. 0xdbff

proc countText(counts: CountTable[int]): string =
  ## The addresses and their counts, colour RAM as ranges.
  var parts: seq[(int, int)]
  var colourRam = newSeq[bool](0x10000)
  for address, count in counts:
    if address.isColourRam:
      colourRam[address] = true
    else:
      parts.add (address, count)
  parts.sort()
  var texts: seq[string]
  for (address, count) in parts:
    texts.add "$" & hexDigits(address, 4) & " (" & $count & "x)"
  let colour = ranges(colourRam)
  if colour.len > 0:
    texts.add "colour RAM " & rangeText(colour)
  if texts.len == 0: "none" else: texts.join(", ")

proc bankingText(m: Machine): string =
  var parts: seq[string]
  if m.basicIn: parts.add "BASIC"
  if m.ioIn: parts.add "I/O"
  if m.charIn: parts.add "CHAR"
  if m.kernalIn: parts.add "KERNAL"
  "$01 = $" & hexDigits(m.ram[1], 2) & " (" & (if parts.len == 0: "all RAM" else: parts.join(", ")) & ")"

proc report(m: Machine, a: Arguments, stop: Stop): seq[string] =
  let c = m.cpu
  result.add "; Ran " & $m.instructions & " instructions, " & $c.cycles & " cycles, from $" & hexDigits(a.start, 4)
  result.add "; Stopped at $" & hexDigits(c.pc, 4) & ": " & $stop
  if stop == Stop.Limit:
    var visited = newSeq[bool](0x10000)
    for pc in m.recentPcs:
      for i in 0 ..< addressingMode[m.ram[pc]].totalBytes:
        visited[(pc + i) and 0xffff] = true
    var line = "; The last instructions ran in " & rangeText(ranges(visited))
    let reads = m.recentIoReads
    if reads.len > 0:
      var texts: seq[string]
      for address in reads:
        texts.add "$" & hexDigits(address, 4)
      line.add ", reading " & texts.join(", ")
    result.add line
  result.add "; CPU: PC $" & hexDigits(c.pc, 4) & " A $" & hexDigits(c.a, 2) & " X $" & hexDigits(c.x, 2) & " Y $" & hexDigits(c.y, 2) &
      " SP $" & hexDigits(c.sp, 2) & " P $" & hexDigits(c.flags, 2)
  result.add "; Banking: " & m.bankingText
  result.add "; Executed: " & rangeText(ranges(m.executed))
  result.add "; Written: " & rangeText(ranges(m.written))
  result.add "; ROM called: " & countText(m.calls)
  result.add "; ROM read: " & rangeText(ranges(m.romRead))
  result.add "; I/O read: " & countText(m.ioReads)
  result.add "; I/O written: " & countText(m.ioWrites)

proc flower*(args: seq[string]): int =
  ## Runs the command line and returns the exit code: 0 when the run stopped
  ## at --until, or without --until at the limit or the return to BASIC; 1
  ## when it stopped anywhere else; 2 for bad arguments.
  if args.len == 1 and args[0] in ["--help", "-h"]:
    for line in help.strip(leading = false).splitLines:
      printOut(line)
    return 0
  var a: Arguments
  let m = newMachine()
  try:
    a = parseArguments(args)
    let problem = imageProblem(a.image, false)
    if problem.len > 0:
      raise newException(ArgumentError, problem)
    m.load(a)
  except ArgumentError as e:
    printErr(e.msg)
    if e.msg == "No file":
      printUsage()
    return 2
  except StateError as e:
    printErr(e.msg)
    return 2
  let stop = m.run(a.until, a.limit)
  for line in m.report(a, stop):
    printOut(line)
  var bytes = newString(0x10000)
  for i in 0 ..< 0x10000:
    bytes[i] = char(m.ram[i])
  writeFile(a.output, bytes)
  printOut("Writing " & a.output & ", for: deflower " & extractFilename(a.output) & " at $0000")
  if stop == Stop.Until or a.until.len == 0 and stop in {Stop.Limit, Stop.Returned}: 0 else: 1

when isMainModule:
  quit(flower(commandLineParams()))
