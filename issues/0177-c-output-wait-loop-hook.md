---
title: C output: a hook on backward branches, so wait loops on interrupts and hardware can end
status: done
labels: enhancement
---

## Goal

The C that `--c` writes (issue 0174) runs single-threaded. A 6502 program waits for its interrupt handler or the
hardware in a tight loop, and in the C nothing changes the memory the loop reads, so it never ends. The port needs a
place to run its interrupt handler, move the raster on, or advance a timer, without knowing every address the program
polls.

## Findings

Raid on Bungeling Bay (`~/dev/raidbb`, `raidbb_out/raidbb.c`), `scroll_frame`:

```c
_wait_irq:
    lda_mem(frame_handshake);                       // lda frame_handshake
    if (!z) goto _wait_irq;                         // bne _wait_irq
    ...
_wait_raster:
    lda_mem(vic_control_1);                         // lda vic_control_1
    if (n) goto _show_copy;                         // bmi _show_copy
    lda_mem(vic_raster);                            // lda vic_raster
    cmp_imm(0xed);                                  // cmp #$ed
    if (c) goto _wait_raster;                       // bcs _wait_raster
```

`frame_handshake` ($ac) is plain RAM that only the line $0a IRQ clears; `$d011`/`$d012` are the raster. Overriding
`MEM` (0174 allows that) handles the raster, but for `$ac` the port has to know the game's address, and every
program polls different ones (a jiffy counter, a flag set by the music IRQ, `$dc0d`).

## Proposal

- Every backward branch and backward `jmp` inside a routine gets a hook before it jumps:
  `if (!z) { M6502_LOOP(0xNNNN); goto _wait_irq; }`, with the branch's address.
- `m6502.h` defines `M6502_LOOP(address)` as nothing unless the port defined it first. A port can count loop passes
  as cycles, run the IRQ every N passes or when a frame's worth of loops went by, or stop on a hang.
- Forward branches get no hook: they can't loop.

## Open questions

- Every backward branch, or only the tight ones (a short loop that reads memory and stores nothing, which is what a
  wait looks like). All is simple and safe; the cost is a call or nothing per loop pass.
- Pass an estimate of the loop's cycles (from `mpu6502`'s `cpuCycles`), so a port can keep a cycle clock without
  0174's left-out cycle counts.
- Loops that run through a call (`jsr wait` in a loop, a routine that tail-calls back): see issue 0178.

## Related

- 0174: the C output.
- 0178: loops across routines.

## Closing note

Done: every branch or `jmp` back, a tail call to a routine at a lower address and `goto m6502_start` too, runs
`M6502_LOOP(address, cycles)` first, with the cycles of the instructions from the target up to the jump, each once
(+1 for a taken branch). `m6502.h` makes it `((void)0)` unless the port defines it before the include. Snippet
`c/hooks.txt`.
