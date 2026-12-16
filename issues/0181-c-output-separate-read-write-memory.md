---
title: C output: separate read and write memory macros, so a port can hook I/O
status: open
priority: medium
labels: enhancement
---

## Goal

The C output (0174) sends every memory access through one lvalue macro, `MEM(address)` (`m6502.h:33/36`): loads
read it, stores assign to it, read-modify-write helpers do both (`inc_mem`: `MEM(a) = m6502_nz(MEM(a) + 1)`). On the
C64 that's right. A port to another machine has to emulate the I/O page ($d000-$dfff): a write to `$d019` acks an
IRQ, a write to `$d400-$d418` is a SID event at a cycle, a read of `$dc01` scans the keyboard, a read of `$d01e`
clears it. With one lvalue the port can't tell a read from a write. It sees an address and has to hand out a pointer.

The output could use `MEM_READ(address)` for reads and `MEM_WRITE(address, value)` for writes. Both would default to
`MEM`, so a port that defines neither works as today.

## Findings

Raid on Bungeling Bay PC port (`~/dev/raidbb/port`, `port.h`, `io.c`) works around it:
- `MEM` returns `&io[reg]` for an I/O address after `io_read(reg)` puts the read value there, and remembers the
  register and value. The next I/O access, or the next clock event, compares: a changed value is taken as a write.
- A write of the value just read goes unseen. `lda $d019 / sta $d019` (ack) is the common case; the port clears
  `$d019` on read instead, which the real chip doesn't do.
- A plain store also runs `io_read` first (the lvalue is fetched before the assignment), so a store to `$d01e` or
  `$dc0d` clears what a read would clear.
- Writes are seen late (at the next access), which skews SID event timing by however long the code runs without
  touching I/O.

All checked in the port; it runs, but each of these is a special case in `io.c`.

## Proposal

- `m6502.h`:
  ```c
  #ifndef MEM_READ
  #define MEM_READ(address) MEM(address)
  #endif
  #ifndef MEM_WRITE
  #define MEM_WRITE(address, value) (MEM(address) = (value))
  #endif
  ```
- The writer emits `a = MEM_READ(x)` for loads, compares and bit tests, and `MEM_WRITE(x, a)` for stores. The RMW
  helpers (`inc_mem`, `dec_mem`, `asl_mem`, `lsr_mem`, `rol_mem`, `ror_mem`) read with `MEM_READ` and write with
  `MEM_WRITE`. The 6502 writes the old value back before the new one on RMW (the dummy write that acks `$d019` with
  `inc $d019`), so a full-accuracy variant would write twice; a comment is enough to start with.
- `m6502_load` keeps writing through `MEM` (loading is not an I/O write).

## Open questions

- Names: `MEM_READ`/`MEM_WRITE`, or `m6502_read`/`m6502_write` functions a port overrides.
- Whether the RMW dummy write is emitted (a second `MEM_WRITE` with the old value) or left out.

## Related

- 0174: the C output.
- 0182: calls into other binaries.
