## Runs Klaus Dormann's 6502 functional test (6502_65C02_functional_tests,
## `6502_functional_test.bin`, decimal mode included) and checks the
## interrupts and the stable illegal opcodes.

import std/[os, unittest]
import mpu6502

proc ramCpu(memory: ref seq[int]): Cpu =
  newCpu(Bus(
    read: proc (address: int): int = memory[address],
    write: proc (address, value: int) = memory[address] = value))

proc program(bytes: openArray[int], at = 0x1000): (Cpu, ref seq[int]) =
  let memory = new seq[int]
  memory[] = newSeq[int](0x10000)
  for i, b in bytes:
    memory[at + i] = b
  var cpu = ramCpu(memory)
  cpu.pc = at
  (cpu, memory)

suite "cpu":
  test "functional test":
    let memory = new seq[int]
    memory[] = newSeq[int](0x10000)
    for i, b in readFile(currentSourcePath.parentDir / "resources" / "6502_functional_test.bin"):
      memory[i] = int(b)
    var cpu = ramCpu(memory)
    cpu.pc = 0x0400
    var steps = 0
    while true:
      let before = cpu.pc
      check cpu.step() == Step.Ran
      inc steps
      if cpu.pc == before:
        break
    checkpoint "trapped at $" & $cpu.pc & " after " & $steps & " instructions"
    check cpu.pc == 0x3469

  test "jsr and rts":
    var (cpu, memory) = program([0x20, 0x00, 0x20])  # jsr $2000
    memory[0x2000] = 0x60  # rts
    discard cpu.step()
    check cpu.pc == 0x2000
    check memory[0x1ff] == 0x10
    check memory[0x1fe] == 0x02
    discard cpu.step()
    check cpu.pc == 0x1003
    check cpu.sp == 0xff

  test "brk pushes the address after its padding byte, with B set":
    var (cpu, memory) = program([0x00, 0xea])
    memory[0xfffe] = 0x00
    memory[0xffff] = 0x30
    cpu.flags = flagUnused
    discard cpu.step()
    check cpu.pc == 0x3000
    check memory[0x1ff] == 0x10
    check memory[0x1fe] == 0x02
    check memory[0x1fd] == (flagUnused or flagBreak)
    check (cpu.flags and flagInterrupt) != 0

  test "irq pushes the pc, without B":
    var (cpu, memory) = program([0xea])
    memory[0xfffe] = 0x00
    memory[0xffff] = 0x30
    cpu.flags = flagUnused
    cpu.irq()
    check cpu.pc == 0x3000
    check memory[0x1ff] == 0x10
    check memory[0x1fe] == 0x00
    check memory[0x1fd] == flagUnused

  test "pc wraps at $ffff":
    var (cpu, _) = program([0xea], 0xffff)
    discard cpu.step()
    check cpu.pc == 0

  test "jam and unstable opcodes stop":
    var (cpu, _) = program([0x02])
    check cpu.step() == Step.Jammed
    check cpu.pc == 0x1000
    var (cpu2, _) = program([0x8b, 0x00])  # xaa #0
    check cpu2.step() == Step.Unstable

  test "illegal read-modify-write opcodes":
    var (cpu, memory) = program([
      0x07, 0x10,  # slo $10
      0x27, 0x11,  # rla $11
      0x47, 0x12,  # sre $12
      0xc7, 0x13,  # dcp $13
      0xe7, 0x14,  # isc $14
      0x87, 0x15,  # sax $15
      0xa7, 0x16]) # lax $16
    memory[0x10] = 0x81
    memory[0x11] = 0x0f
    memory[0x12] = 0x03
    memory[0x13] = 0x05
    memory[0x14] = 0x01
    memory[0x16] = 0x5a
    cpu.a = 0x10
    discard cpu.step()
    check memory[0x10] == 0x02
    check cpu.a == 0x12
    check (cpu.flags and flagCarry) != 0
    discard cpu.step()  # rol: $0f -> $1f with carry in
    check memory[0x11] == 0x1f
    check cpu.a == 0x12
    discard cpu.step()  # lsr: $03 -> $01, carry out
    check memory[0x12] == 0x01
    check cpu.a == 0x13
    discard cpu.step()  # dec: $05 -> $04, cmp $13
    check memory[0x13] == 0x04
    check (cpu.flags and flagCarry) != 0
    cpu.flags = cpu.flags or flagCarry
    discard cpu.step()  # inc: $01 -> $02, sbc
    check memory[0x14] == 0x02
    check cpu.a == 0x11
    cpu.x = 0x0f
    discard cpu.step()
    check memory[0x15] == 0x01
    discard cpu.step()
    check cpu.a == 0x5a
    check cpu.x == 0x5a

  test "illegal immediate opcodes":
    var (cpu, _) = program([
      0x0b, 0x80,  # anc #$80
      0x4b, 0x03,  # alr #$03
      0xcb, 0x02]) # axs #$02
    cpu.a = 0xff
    discard cpu.step()
    check cpu.a == 0x80
    check (cpu.flags and flagCarry) != 0
    cpu.a = 0x07
    discard cpu.step()
    check cpu.a == 0x01
    check (cpu.flags and flagCarry) != 0
    cpu.a = 0x0f
    cpu.x = 0x05
    discard cpu.step()
    check cpu.x == 0x03
    check (cpu.flags and flagCarry) != 0
