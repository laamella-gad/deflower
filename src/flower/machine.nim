## The machine flower runs code on: a 6502 with 64K of RAM, the processor
## port's banking at $00/$01, no ROM images, and I/O that only remembers
## what was written (the raster line follows the cycles, no key is pressed).
## It records what the run did: executed, written and ROM-read memory, the
## ROM entries called and the I/O registers read and written.

import std/tables
import mpu6502

const
  sysReturn* = 0xe146
    ## The address a program started with SYS returns to.
  recentSize = 256
    ## The instructions the report shows the loop of, when the run doesn't stop.
  cyclesPerLine = 63
  rasterLines = 312

type
  Stop* {.pure.} = enum
    Until = "reached --until"
    Limit = "instruction limit"
    Returned = "returned to BASIC"
    Jammed = "jammed"
    Unstable = "unstable illegal opcode"
    Brk = "brk with the KERNAL banked in"

  Machine* = ref object
    cpu*: Cpu
    ram*: seq[int]
    io*: seq[int]
      ## $d000-$dfff as last written; colour RAM is in it.
    written*, executed*, romRead*: seq[bool]
    ioReads*, ioWrites*, calls*: CountTable[int]
    instructions*: int
    returnSp*: int
      ## The stack pointer after an rts to `sysReturn`, or -1.
    recentPcs: array[recentSize, int]
    recentIo: seq[(int, int)]
      ## The I/O reads of the last instructions: instruction number, address.

func banking*(m: Machine): int =
  ## The LORAM, HIRAM and CHAREN bits: the port's outputs, and 1 for inputs.
  (m.ram[1] or (not m.ram[0])) and 7

func basicIn*(m: Machine): bool = (m.banking and 3) == 3
func kernalIn*(m: Machine): bool = (m.banking and 2) != 0
func ioIn*(m: Machine): bool = (m.banking and 3) != 0 and (m.banking and 4) != 0
func charIn*(m: Machine): bool = (m.banking and 3) != 0 and (m.banking and 4) == 0

func inRom*(m: Machine, address: int): bool =
  (address in 0xa000 .. 0xbfff and m.basicIn) or (address >= 0xe000 and m.kernalIn)

func raster(m: Machine): int =
  int(m.cpu.cycles div cyclesPerLine) mod rasterLines

proc readIo(m: Machine, address: int): int =
  m.ioReads.inc address
  m.recentIo.add (m.instructions, address)
  if m.recentIo.len > 2 * recentSize:
    m.recentIo = m.recentIo[recentSize .. ^1]
  case address
  of 0xd011: (m.io[0x11] and 0x7f) or (if m.raster >= 0x100: 0x80 else: 0)
  of 0xd012: m.raster and 0xff
  of 0xdc01: 0xff  # no key pressed, no joystick
  else: m.io[address - 0xd000]

proc read(m: Machine, address: int): int =
  if address >= 0xd000 and address < 0xe000:
    if m.ioIn:
      return m.readIo(address)
    if m.charIn:
      m.romRead[address] = true
  elif m.inRom(address):
    m.romRead[address] = true
  m.ram[address]

func opcodeAt(m: Machine, address: int): int =
  ## The byte the CPU fetches at `address`, without recording a read: I/O
  ## when it is banked in there, else the RAM (the ROMs aren't run).
  if address >= 0xd000 and address < 0xe000 and m.ioIn: m.io[address - 0xd000] else: m.ram[address]

proc write(m: Machine, address, value: int) =
  if address >= 0xd000 and address < 0xe000 and m.ioIn:
    m.ioWrites.inc address
    m.io[address - 0xd000] = value
  else:
    m.ram[address] = value
    m.written[address] = true

proc newMachine*(): Machine =
  let m = Machine(ram: newSeq[int](0x10000), io: newSeq[int](0x1000), written: newSeq[bool](0x10000),
      executed: newSeq[bool](0x10000), romRead: newSeq[bool](0x10000), returnSp: -1)
  m.cpu = newCpu(Bus(
    read: proc (address: int): int = m.read(address),
    write: proc (address, value: int) = m.write(address, value)))
  m

proc startFromSys*(m: Machine, address: int) =
  ## Starts at `address` the way SYS does: the stack holds the return to
  ## BASIC.
  m.cpu.sp = 0xf8
  m.cpu.push((sysReturn - 1) shr 8)
  m.cpu.push((sysReturn - 1) and 0xff)
  m.written[0x1f7] = false
  m.written[0x1f8] = false
  m.returnSp = 0xf8
  m.cpu.flags = flagUnused
  m.cpu.pc = address

proc run*(m: Machine, until: seq[int], limit: int): Stop =
  ## Runs until the PC reaches one of `until` (after at least one
  ## instruction), or `limit` instructions have run, or the code can't go on.
  ## A jump into a banked-in ROM is a call: it is recorded and returns at once.
  while true:
    let pc = m.cpu.pc
    if m.instructions > 0 and pc in until:
      return Stop.Until
    if pc == sysReturn and m.cpu.sp == m.returnSp:
      return Stop.Returned
    if m.instructions >= limit:
      return Stop.Limit
    if m.inRom(pc):
      m.calls.inc pc
      let low = m.cpu.pull()
      m.cpu.pc = ((m.cpu.pull() shl 8 or low) + 1) and 0xffff
      m.cpu.cycles += 6
    elif m.opcodeAt(pc) == 0 and m.kernalIn:
      return Stop.Brk
    else:
      let size = addressingMode[m.opcodeAt(pc)].totalBytes
      case m.cpu.step()
      of Step.Jammed: return Stop.Jammed
      of Step.Unstable: return Stop.Unstable
      of Step.Ran: discard
      for i in 0 ..< size:
        m.executed[(pc + i) and 0xffff] = true
    m.recentPcs[m.instructions mod recentSize] = pc
    inc m.instructions

proc recentPcs*(m: Machine): seq[int] =
  ## The PCs of the last instructions, at most 256.
  for i in max(0, m.instructions - recentSize) ..< m.instructions:
    result.add m.recentPcs[i mod recentSize]

proc recentIoReads*(m: Machine): seq[int] =
  ## The I/O registers the last 256 instructions read.
  for (instruction, address) in m.recentIo:
    if instruction >= m.instructions - recentSize and address notin result:
      result.add address
