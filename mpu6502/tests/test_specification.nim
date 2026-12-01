## Checks the opcode table against `opcodes.txt`, which the Java mpu6502
## printed: per opcode its name, addressing mode, illegal, cycles and special
## cycles, then the instruction's name, opcode, addressing mode, illegal,
## cycles and special cycles, or "-" where there is none.

import std/[options, os, random, strutils, tables, unittest]
import mpu6502

suite "specification":
  test "every opcode decodes like the Java table":
    var count = 0
    for line in lines(currentSourcePath.parentDir / "opcodes.txt"):
      let f = line.splitWhitespace
      let nr = parseHexInt(f[0])
      checkpoint line
      check opcodeName[nr] == f[1]
      check $addressingMode[nr] == f[2]
      check $illegal[nr] == f[3]
      check $cpuCycles[nr] == f[4]
      check $specialCycles[nr] == f[5]
      let instruction = instructionByNr[nr]
      if f[6] == "-":
        check instruction.isNone
      else:
        check instruction.isSome
        let i = instruction.get
        check i.nr == nr
        check i.name == f[6]
        check $i.opcode == f[7]
        check $i.addressingMode == f[8]
        check $i.illegal == f[9]
        check $i.cycles == f[10]
        check $i.specialCycles == f[11]
      inc count
    check count == 256

  test "total bytes":
    check AddressingMode.None.totalBytes == 1
    check AddressingMode.Relative.totalBytes == 2
    check AddressingMode.Indirect.totalBytes == 3

  test "find":
    check find(Opcode.LDA, AddressingMode.Immediate).get.nr == 0xa9
    check find(Opcode.JMP, AddressingMode.Immediate).isNone
    check find(Opcode.JMP).len == 2

  test "operand syntax":
    check operandSyntax(AddressingMode.IndY, "$fb", "") == "($fb), y"
    check operandSyntax(AddressingMode.AbsoluteX, "", "table") == "table, x"
    check operandSyntax(AddressingMode.Relative, "", "loop") == "loop"
    check operandSyntax(AddressingMode.Accumulator, "", "") == ""

  test "semantics":
    let lda = find(Opcode.LDA, AddressingMode.AbsoluteY).get
    check lda.registersRead == {Register.Y}
    check lda.registersWritten == {Register.A}
    check lda.flagsWritten == {Flag.Z, Flag.N}
    check lda.memoryAccess == MemoryAccess.Read
    check find(Opcode.ASL, AddressingMode.Accumulator).get.memoryAccess == MemoryAccess.None
    check find(Opcode.ASL, AddressingMode.Accumulator).get.registersWritten == {Register.A}
    check find(Opcode.DCP, AddressingMode.ZeroPage).get.memoryAccess == MemoryAccess.ReadModifyWrite
    check find(Opcode.SAX, AddressingMode.ZeroPageY).get.registersRead == {Register.A, Register.X, Register.Y}
    check find(Opcode.JMP, AddressingMode.Indirect).get.memoryAccess == MemoryAccess.Flow
    check find(Opcode.ORA, AddressingMode.Immediate).get.memoryAccess == MemoryAccess.None

suite "semantics against the emulator":
  # Runs each instruction the emulator has from random states and checks that
  # it changes only the registers and flags it writes, that the ones it
  # doesn't read make no difference, and that it accesses its operand's
  # memory as it says.
  const
    code = 0x1000
    pointer = 0x40
    target = 0x3456
    flagBits: array[Flag, int] = [flagCarry, flagZero, flagInterrupt, flagDecimal, flagOverflow, flagNegative]

  type
    Access = object
      reads, writes: seq[int]
    State = object
      cpu: Cpu
      memory: Table[int, int]
        ## What the instruction wrote, by address.
      access: Access

  proc get(cpu: Cpu, register: Register): int =
    case register
    of Register.A: cpu.a
    of Register.X: cpu.x
    of Register.Y: cpu.y
    of Register.S: cpu.sp

  proc set(cpu: var Cpu, register: Register, value: int) =
    case register
    of Register.A: cpu.a = value
    of Register.X: cpu.x = value
    of Register.Y: cpu.y = value
    of Register.S: cpu.sp = value

  proc run(instruction: Instruction, start: Cpu, operand: int): State =
    ## One step of the instruction from the registers in `start`, with the
    ## operand bytes pointing at `target` (through `pointer` for an indirect
    ## mode) and memory filled from `operand`.
    let memory = new Table[int, int]
    let accesses = new Access
    memory[code] = instruction.nr
    let base = case instruction.addressingMode
      of AddressingMode.AbsoluteX: target - start.x
      of AddressingMode.AbsoluteY: target - start.y
      of AddressingMode.ZeroPageX: (pointer - start.x) and 0xff
      of AddressingMode.ZeroPageY: (pointer - start.y) and 0xff
      of AddressingMode.IndX: (pointer - start.x) and 0xff
      of AddressingMode.ZeroPage, AddressingMode.IndY: pointer
      of AddressingMode.Immediate: operand
      else: target
    memory[code + 1] = base and 0xff
    memory[code + 2] = base shr 8
    let indirect = if instruction.addressingMode == AddressingMode.IndY: target - start.y else: target
    memory[pointer] = indirect and 0xff
    memory[pointer + 1] = indirect shr 8 and 0xff
    var cpu = start
    cpu.pc = code
    cpu.bus = Bus(
      read: proc (address: int): int =
        accesses.reads.add address
        memory[].getOrDefault(address, (address * 7919 + operand * 31) and 0xff),
      write: proc (address, value: int) =
        accesses.writes.add address
        memory[address] = value)
    check cpu.step() == Step.Ran
    for address in [code, code + 1, code + 2, pointer, pointer + 1]:
      if address notin accesses.writes:
        memory[].del address
    State(cpu: cpu, memory: memory[], access: accesses[])

  proc randomCpu(rand: var Rand): Cpu =
    result = newCpu(Bus())
    result.a = rand.rand(255)
    result.x = rand.rand(255)
    result.y = rand.rand(255)
    result.sp = rand.rand(255)
    result.flags = rand.rand(255) or flagUnused and not flagBreak

  test "every instruction":
    var rand = initRand(6502)
    for instruction in instructions:
      if instruction.opcode in {Opcode.XAA, Opcode.AHX, Opcode.TAS, Opcode.SHX, Opcode.SHY} or
          instruction.opcode == Opcode.LAX and instruction.addressingMode == AddressingMode.Immediate:
        continue  # unstable: the emulator doesn't run them
      checkpoint instruction.name
      let mode = instruction.addressingMode
      let effective = case mode
        of AddressingMode.ZeroPage, AddressingMode.ZeroPageX, AddressingMode.ZeroPageY: pointer
        of AddressingMode.Absolute, AddressingMode.AbsoluteX, AddressingMode.AbsoluteY, AddressingMode.IndX,
            AddressingMode.IndY: target
        else: -1
      for round in 0 ..< 40:
        let start = randomCpu(rand)
        let seed = rand.rand(255)
        let after = run(instruction, start, seed)
        for register in Register:
          if register notin instruction.registersWritten:
            check after.cpu.get(register) == start.get(register)
        for flag in Flag:
          if flag notin instruction.flagsWritten:
            check (after.cpu.flags and flagBits[flag]) == (start.flags and flagBits[flag])
        if effective != -1 and instruction.opcode notin {Opcode.JMP, Opcode.JSR}:
          let read = effective in after.access.reads
          let written = effective in after.access.writes
          case instruction.memoryAccess
          of MemoryAccess.Read: check read and not written
          of MemoryAccess.Write: check written
          of MemoryAccess.ReadModifyWrite: check read and written
          else: check false
        else:
          check instruction.memoryAccess in {MemoryAccess.None, MemoryAccess.Flow}
        for register in Register:
          if register notin instruction.registersRead:
            var other = start
            other.set(register, start.get(register) xor (1 + rand.rand(254)))
            let changed = run(instruction, other, seed)
            check changed.memory == after.memory
            check changed.cpu.pc == after.cpu.pc
            check changed.cpu.flags == after.cpu.flags
            for written in instruction.registersWritten:
              check written == register or changed.cpu.get(written) == after.cpu.get(written)
        for flag in Flag:
          if flag notin instruction.flagsRead:
            var other = start
            other.flags = start.flags xor flagBits[flag]
            let changed = run(instruction, other, seed)
            check changed.memory == after.memory
            check changed.cpu.pc == after.cpu.pc
            for register in Register:
              check changed.cpu.get(register) == after.cpu.get(register)
            for written in instruction.flagsWritten:
              check written == flag or
                  (changed.cpu.flags and flagBits[written]) == (after.cpu.flags and flagBits[written])
