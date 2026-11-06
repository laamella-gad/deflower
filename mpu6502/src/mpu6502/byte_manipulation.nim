## Small conversions between bytes, signed bytes and words.

func toByte*(v: int): int =
  ## The low byte of `v`.
  v and 0xff

func toSignedByte*(v: int): int =
  ## The low byte of `v` read as a signed byte, -128 to 127.
  int(cast[int8](v and 0xff))

func branchTarget*(address, offset: int): int =
  ## Where a branch at `address` with this offset byte goes. The program
  ## counter wraps around $ffff, as on the 6502.
  (address + 2 + toSignedByte(offset)) and 0xffff

func branchDistance*(address, target: int): int =
  ## The offset a branch at `address` needs to reach `target`, wrapping
  ## around $ffff as 64tass does; out of range when not in -128..127.
  result = (target - (address + 2)) and 0xffff
  if result >= 0x8000:
    result -= 0x10000

func word*(lo, hi: int): int =
  ## The word with these low and high bytes.
  (toByte(hi) shl 8) + toByte(lo)
