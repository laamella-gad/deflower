import std/unittest
import mpu6502

suite "byte manipulation":
  test "to signed byte, positive":
    check toSignedByte(10) == 10

  test "to signed byte, negative":
    check toSignedByte(-10) == -10
    check toSignedByte(0xffff) == -1

  test "word":
    check word(0x34, 0x12) == 0x1234
    check word(0x134, 0x212) == 0x1234

  test "branch target wraps around $ffff":
    check branchTarget(0xc000, 0x02) == 0xc004
    check branchTarget(0x0000, 0xd5) == 0xffd7
    check branchTarget(0xfffd, 0x10) == 0x000f

  test "branch distance wraps around $ffff":
    check branchDistance(0xc000, 0xc004) == 2
    check branchDistance(0x0000, 0xffd7) == -43
    check branchDistance(0xfffd, 0x000f) == 0x10
    check branchDistance(0xc000, 0xc0ca) == 200
