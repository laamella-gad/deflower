## A 6502 (NMOS) emulator, ported from the Java mpu6502's `Mpu6502`: give it
## a bus, set the registers, and call `step` until done. It runs the
## documented instructions and the stable illegal ones, with the NMOS
## decimal mode and the cycle counts of the opcode table.

import std/options
import specification

const
  flagCarry* = 0x01
  flagZero* = 0x02
  flagInterrupt* = 0x04
  flagDecimal* = 0x08
  flagBreak* = 0x10
  flagUnused* = 0x20
  flagOverflow* = 0x40
  flagNegative* = 0x80
  nmiVector* = 0xfffa
  resetVector* = 0xfffc
  irqVector* = 0xfffe

type
  Step* {.pure.} = enum
    ## What a `step` did.
    Ran       ## ran one instruction
    Jammed    ## hit a JAM opcode; the PC stays on it
    Unstable  ## hit an illegal opcode without a stable result (XAA, LAX #,
              ## AHX, TAS, SHX, SHY); the PC stays on it

  Bus* = object
    ## The processor's view of the machine.
    read*: proc (address: int): int
    write*: proc (address, value: int)

  Cpu* = object
    a*, x*, y*: int
    sp*: int
    pc*: int
    flags*: int
    cycles*: int64
    bus*: Bus

const
  opcodeOf: array[256, Opcode] = (func: array[256, Opcode] =
    for nr in 0 .. 255:
      if instructionByNr[nr].isSome:
        result[nr] = instructionByNr[nr].get.opcode)()
  unstable = {Opcode.XAA, Opcode.AHX, Opcode.TAS, Opcode.SHX, Opcode.SHY}

func newCpu*(bus: Bus): Cpu =
  Cpu(sp: 0xff, flags: flagUnused or flagInterrupt, bus: bus)

proc read(cpu: Cpu, address: int): int {.inline.} =
  cpu.bus.read(address and 0xffff)

proc write(cpu: Cpu, address, value: int) {.inline.} =
  cpu.bus.write(address and 0xffff, value and 0xff)

proc readWord*(cpu: Cpu, address: int): int =
  cpu.read(address) or cpu.read(address + 1) shl 8

proc push*(cpu: var Cpu, value: int) =
  cpu.write(0x100 + cpu.sp, value)
  cpu.sp = (cpu.sp - 1) and 0xff

proc pull*(cpu: var Cpu): int =
  cpu.sp = (cpu.sp + 1) and 0xff
  cpu.read(0x100 + cpu.sp)

proc setFlag(cpu: var Cpu, flag: int, on: bool) {.inline.} =
  cpu.flags = if on: cpu.flags or flag else: cpu.flags and not flag

proc isSet(cpu: Cpu, flag: int): bool {.inline.} =
  (cpu.flags and flag) != 0

proc setNZ(cpu: var Cpu, value: int) {.inline.} =
  cpu.setFlag(flagZero, (value and 0xff) == 0)
  cpu.setFlag(flagNegative, (value and 0x80) != 0)

proc adc(cpu: var Cpu, data: int) =
  let carry = cpu.flags and flagCarry
  if cpu.isSet(flagDecimal):
    var temp = (cpu.a and 0xf) + (data and 0xf) + carry
    if temp > 0x9:
      temp += 0x6
    temp = (if temp <= 0x0f: (temp and 0xf) else: (temp and 0xf) + 0x10) + (cpu.a and 0xf0) + (data and 0xf0)
    cpu.setFlag(flagZero, ((cpu.a + data + carry) and 0xff) == 0)
    cpu.setFlag(flagNegative, (temp and 0x80) != 0)
    cpu.setFlag(flagOverflow, ((cpu.a xor temp) and 0x80) != 0 and ((cpu.a xor data) and 0x80) == 0)
    if (temp and 0x1f0) > 0x90:
      temp += 0x60
    cpu.setFlag(flagCarry, (temp and 0xff0) > 0xf0)
    cpu.a = temp and 0xff
  else:
    let temp = cpu.a + data + carry
    cpu.setNZ(temp)
    cpu.setFlag(flagOverflow, ((cpu.a xor data) and 0x80) == 0 and ((cpu.a xor temp) and 0x80) != 0)
    cpu.setFlag(flagCarry, temp > 0xff)
    cpu.a = temp and 0xff

proc sbc(cpu: var Cpu, data: int) =
  let borrow = (cpu.flags and flagCarry) xor flagCarry
  let temp = cpu.a - data - borrow
  cpu.setNZ(temp)
  cpu.setFlag(flagCarry, temp >= 0)
  cpu.setFlag(flagOverflow, ((cpu.a xor temp) and 0x80) != 0 and ((cpu.a xor data) and 0x80) != 0)
  if cpu.isSet(flagDecimal):
    var low = (cpu.a and 0xf) - (data and 0xf) - borrow
    var result = if (low and 0x10) != 0: ((low - 6) and 0xf) or ((cpu.a and 0xf0) - (data and 0xf0) - 0x10)
                 else: (low and 0xf) or ((cpu.a and 0xf0) - (data and 0xf0))
    if (result and 0x100) != 0:
      result -= 0x60
    cpu.a = result and 0xff
  else:
    cpu.a = temp and 0xff

proc compare(cpu: var Cpu, register, data: int) =
  cpu.setNZ(register - data)
  cpu.setFlag(flagCarry, register >= data)

proc asl(cpu: var Cpu, value: int): int =
  cpu.setFlag(flagCarry, (value and 0x80) != 0)
  result = (value shl 1) and 0xff
  cpu.setNZ(result)

proc lsr(cpu: var Cpu, value: int): int =
  cpu.setFlag(flagCarry, (value and 1) != 0)
  result = value shr 1
  cpu.setNZ(result)

proc rol(cpu: var Cpu, value: int): int =
  result = ((value shl 1) or (cpu.flags and flagCarry)) and 0xff
  cpu.setFlag(flagCarry, (value and 0x80) != 0)
  cpu.setNZ(result)

proc ror(cpu: var Cpu, value: int): int =
  result = (value shr 1) or ((cpu.flags and flagCarry) shl 7)
  cpu.setFlag(flagCarry, (value and 1) != 0)
  cpu.setNZ(result)

proc interrupt(cpu: var Cpu, vector, returnAddress: int, brk: bool) =
  cpu.push(returnAddress shr 8)
  cpu.push(returnAddress and 0xff)
  cpu.push(cpu.flags or flagUnused or (if brk: flagBreak else: 0))
  cpu.flags = (cpu.flags or flagInterrupt) and not flagBreak
  cpu.pc = cpu.readWord(vector)
  cpu.cycles += 7

proc irq*(cpu: var Cpu) =
  ## An interrupt request, taken whatever the I flag says.
  cpu.interrupt(irqVector, cpu.pc, false)

proc nmi*(cpu: var Cpu) =
  cpu.interrupt(nmiVector, cpu.pc, false)

proc reset*(cpu: var Cpu) =
  cpu.flags = cpu.flags or flagInterrupt
  cpu.sp = (cpu.sp - 3) and 0xff
  cpu.pc = cpu.readWord(resetVector)

proc step*(cpu: var Cpu): Step =
  ## Runs the instruction at the PC.
  let op = cpu.read(cpu.pc)
  let mode = addressingMode[op]
  if mode == AddressingMode.Jam:
    return Step.Jammed
  let opcode = opcodeOf[op]
  if opcode in unstable or (opcode == Opcode.LAX and mode == AddressingMode.Immediate):
    return Step.Unstable
  let operand = cpu.pc + 1
  let next = (cpu.pc + mode.totalBytes) and 0xffff
  var crossed = false
  template indexed(base, index: int): int =
    let b = base
    crossed = ((b + index) and 0xff00) != (b and 0xff00)
    (b + index) and 0xffff
  let address =
    case mode
    of AddressingMode.Immediate: operand and 0xffff
    of AddressingMode.ZeroPage: cpu.read(operand)
    of AddressingMode.ZeroPageX: (cpu.read(operand) + cpu.x) and 0xff
    of AddressingMode.ZeroPageY: (cpu.read(operand) + cpu.y) and 0xff
    of AddressingMode.Absolute: cpu.readWord(operand)
    of AddressingMode.AbsoluteX: indexed(cpu.readWord(operand), cpu.x)
    of AddressingMode.AbsoluteY: indexed(cpu.readWord(operand), cpu.y)
    of AddressingMode.IndX:
      let pointer = (cpu.read(operand) + cpu.x) and 0xff
      cpu.read(pointer) or cpu.read((pointer + 1) and 0xff) shl 8
    of AddressingMode.IndY:
      let pointer = cpu.read(operand)
      indexed(cpu.read(pointer) or cpu.read((pointer + 1) and 0xff) shl 8, cpu.y)
    of AddressingMode.Indirect:
      let pointer = cpu.readWord(operand)
      cpu.read(pointer) or cpu.read((pointer and 0xff00) or ((pointer + 1) and 0xff)) shl 8
    of AddressingMode.Relative:
      let offset = cpu.read(operand)
      (next + (if offset < 0x80: offset else: offset - 0x100)) and 0xffff
    else: 0
  cpu.cycles += cpuCycles[op]
  if crossed and specialCycles[op]:
    cpu.cycles += 1
  cpu.pc = next
  template value: int = cpu.read(address)
  template modify(body: untyped): int =
    ## Reads the operand as `it`, writes `body` back and returns it.
    var changed: int
    if mode == AddressingMode.Accumulator:
      let it {.inject.} = cpu.a
      changed = body
      cpu.a = changed
    else:
      let it {.inject.} = value
      cpu.write(address, it)  # the 6502 writes the old value first
      changed = body
      cpu.write(address, changed)
    changed
  template branch(condition: bool) =
    if condition:
      cpu.cycles += (if (address and 0xff00) != (next and 0xff00): 2 else: 1)
      cpu.pc = address
  case opcode
  of Opcode.ADC: cpu.adc(value)
  of Opcode.SBC: cpu.sbc(value)
  of Opcode.AND:
    cpu.a = cpu.a and value
    cpu.setNZ(cpu.a)
  of Opcode.ORA:
    cpu.a = cpu.a or value
    cpu.setNZ(cpu.a)
  of Opcode.EOR:
    cpu.a = cpu.a xor value
    cpu.setNZ(cpu.a)
  of Opcode.CMP: cpu.compare(cpu.a, value)
  of Opcode.CPX: cpu.compare(cpu.x, value)
  of Opcode.CPY: cpu.compare(cpu.y, value)
  of Opcode.BIT:
    let data = value
    cpu.setFlag(flagZero, (data and cpu.a) == 0)
    cpu.flags = (cpu.flags and not (flagNegative or flagOverflow)) or (data and (flagNegative or flagOverflow))
  of Opcode.LDA:
    cpu.a = value
    cpu.setNZ(cpu.a)
  of Opcode.LDX:
    cpu.x = value
    cpu.setNZ(cpu.x)
  of Opcode.LDY:
    cpu.y = value
    cpu.setNZ(cpu.y)
  of Opcode.LAX:
    cpu.a = value
    cpu.x = cpu.a
    cpu.setNZ(cpu.a)
  of Opcode.STA: cpu.write(address, cpu.a)
  of Opcode.STX: cpu.write(address, cpu.x)
  of Opcode.STY: cpu.write(address, cpu.y)
  of Opcode.SAX: cpu.write(address, cpu.a and cpu.x)
  of Opcode.ASL: discard modify(cpu.asl(it))
  of Opcode.LSR: discard modify(cpu.lsr(it))
  of Opcode.ROL: discard modify(cpu.rol(it))
  of Opcode.ROR: discard modify(cpu.ror(it))
  of Opcode.INC:
    cpu.setNZ(modify((it + 1) and 0xff))
  of Opcode.DEC:
    cpu.setNZ(modify((it - 1) and 0xff))
  of Opcode.SLO:
    cpu.a = cpu.a or modify(cpu.asl(it))
    cpu.setNZ(cpu.a)
  of Opcode.RLA:
    cpu.a = cpu.a and modify(cpu.rol(it))
    cpu.setNZ(cpu.a)
  of Opcode.SRE:
    cpu.a = cpu.a xor modify(cpu.lsr(it))
    cpu.setNZ(cpu.a)
  of Opcode.RRA:
    cpu.adc(modify(cpu.ror(it)))
  of Opcode.DCP:
    cpu.compare(cpu.a, modify((it - 1) and 0xff))
  of Opcode.ISC:
    cpu.sbc(modify((it + 1) and 0xff))
  of Opcode.ANC:
    cpu.a = cpu.a and value
    cpu.setNZ(cpu.a)
    cpu.setFlag(flagCarry, (cpu.a and 0x80) != 0)
  of Opcode.ALR:
    cpu.a = cpu.lsr(cpu.a and value)
  of Opcode.ARR:
    cpu.a = ((cpu.a and value) shr 1) or ((cpu.flags and flagCarry) shl 7)
    cpu.setNZ(cpu.a)
    cpu.setFlag(flagCarry, (cpu.a and 0x40) != 0)
    cpu.setFlag(flagOverflow, (((cpu.a shr 6) xor (cpu.a shr 5)) and 1) != 0)
  of Opcode.AXS:
    let temp = (cpu.a and cpu.x) - value
    cpu.setFlag(flagCarry, temp >= 0)
    cpu.x = temp and 0xff
    cpu.setNZ(cpu.x)
  of Opcode.LAS:
    cpu.a = value and cpu.sp
    cpu.x = cpu.a
    cpu.sp = cpu.a
    cpu.setNZ(cpu.a)
  of Opcode.NOP:
    if mode notin {AddressingMode.None, AddressingMode.Immediate}:
      discard value
  of Opcode.INX:
    cpu.x = (cpu.x + 1) and 0xff
    cpu.setNZ(cpu.x)
  of Opcode.INY:
    cpu.y = (cpu.y + 1) and 0xff
    cpu.setNZ(cpu.y)
  of Opcode.DEX:
    cpu.x = (cpu.x - 1) and 0xff
    cpu.setNZ(cpu.x)
  of Opcode.DEY:
    cpu.y = (cpu.y - 1) and 0xff
    cpu.setNZ(cpu.y)
  of Opcode.TAX:
    cpu.x = cpu.a
    cpu.setNZ(cpu.x)
  of Opcode.TAY:
    cpu.y = cpu.a
    cpu.setNZ(cpu.y)
  of Opcode.TXA:
    cpu.a = cpu.x
    cpu.setNZ(cpu.a)
  of Opcode.TYA:
    cpu.a = cpu.y
    cpu.setNZ(cpu.a)
  of Opcode.TSX:
    cpu.x = cpu.sp
    cpu.setNZ(cpu.x)
  of Opcode.TXS: cpu.sp = cpu.x
  of Opcode.PHA: cpu.push(cpu.a)
  of Opcode.PHP: cpu.push(cpu.flags or flagBreak or flagUnused)
  of Opcode.PLA:
    cpu.a = cpu.pull()
    cpu.setNZ(cpu.a)
  of Opcode.PLP: cpu.flags = (cpu.pull() or flagUnused) and not flagBreak
  of Opcode.CLC: cpu.setFlag(flagCarry, false)
  of Opcode.SEC: cpu.setFlag(flagCarry, true)
  of Opcode.CLI: cpu.setFlag(flagInterrupt, false)
  of Opcode.SEI: cpu.setFlag(flagInterrupt, true)
  of Opcode.CLD: cpu.setFlag(flagDecimal, false)
  of Opcode.SED: cpu.setFlag(flagDecimal, true)
  of Opcode.CLV: cpu.setFlag(flagOverflow, false)
  of Opcode.BCC: branch(not cpu.isSet(flagCarry))
  of Opcode.BCS: branch(cpu.isSet(flagCarry))
  of Opcode.BEQ: branch(cpu.isSet(flagZero))
  of Opcode.BNE: branch(not cpu.isSet(flagZero))
  of Opcode.BMI: branch(cpu.isSet(flagNegative))
  of Opcode.BPL: branch(not cpu.isSet(flagNegative))
  of Opcode.BVS: branch(cpu.isSet(flagOverflow))
  of Opcode.BVC: branch(not cpu.isSet(flagOverflow))
  of Opcode.JMP: cpu.pc = address
  of Opcode.JSR:
    let returnAddress = (next - 1) and 0xffff
    cpu.push(returnAddress shr 8)
    cpu.push(returnAddress and 0xff)
    cpu.pc = address
  of Opcode.RTS:
    let low = cpu.pull()
    cpu.pc = ((cpu.pull() shl 8 or low) + 1) and 0xffff
  of Opcode.RTI:
    cpu.flags = (cpu.pull() or flagUnused) and not flagBreak
    let low = cpu.pull()
    cpu.pc = cpu.pull() shl 8 or low
  of Opcode.BRK:
    cpu.cycles -= 7
    cpu.interrupt(irqVector, (cpu.pc + 1) and 0xffff, true)
  of Opcode.XAA, Opcode.AHX, Opcode.TAS, Opcode.SHX, Opcode.SHY:
    discard
  Step.Ran
