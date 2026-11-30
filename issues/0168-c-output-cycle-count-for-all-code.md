---
title: C output: count the cycles of all code, not only loop bodies, so a port can keep an exact clock
status: open
priority: medium
labels: enhancement
---

## Goal

The C output's only timing information is `M6502_LOOP(address, cycles)` before backward branches (0161). A port
that keeps a cycle clock from it (raster position, raster IRQ timing, CIA timers, SID event times) sees only the
time spent in loops: straight-line code, calls and returns, and the part of a routine outside its loops cost
nothing. The clock runs slow by a factor that changes from routine to routine. The C should carry the cycles of
every instruction somewhere a port can add them up, cheaply enough to leave on.

## Findings

Raid on Bungeling Bay PC port (`~/dev/raidbb/port`):
- Loop counts check out by hand (`dex / bpl` = 5, a raster wait `lda abs / cmp # / bcs / dex / bpl` = 13).
- The game paces itself to the raster IRQs and spends most of a frame in loops, so the pace still comes out right:
  ~48 game updates/s against ~49 measured in VICE (NOTES.md, "Timing" and "PC port").
- What the port can't get right: where in the frame a write lands (raster splits drawn from the registers as they are
  at a line's end), and the original's slow-downs on heavy frames (a diagonal scroll takes ~34,000 real cycles,
  about two frames; the port's clock sees much less).

## Proposal

Options, cheapest first:
- **Per routine:** a hook at each function's entry with the cycles of the routine's straight path. Cheap, but
  wrong for routines with branches.
- **Per basic block:** `M6502_CYCLES(n)` at the start of each block (after each label and each branch), `n` = the
  block's instructions, no page-cross or branch-taken extras. A port defines it as `port_cycles += n` or as nothing.
  A taken branch adds 1 cycle (+1 on a page cross): emit `M6502_CYCLES(1)` in the taken path of the `if`, or fold
  it into the target block. Indexed reads crossing a page are left out (or counted with a runtime check under a
  second macro).
- **Per instruction:** each helper (`lda_imm`, `sta`, ...) adds its own cycles. Exact but the most code.

With per-block counts, `M6502_LOOP` would keep only its "run events now" job and pass 0 cycles (or keep its count
and the blocks inside the loop skip theirs; one or the other, not both).

## Open questions

- Which granularity. Per basic block looks like the right trade.
- Whether `jsr`/`rts` (6 cycles each) are counted at the call site or in the callee.
- Whether a separate "check events" hook is needed outside loops (a long straight routine would then pass many
  raster lines before the next `M6502_LOOP`), or whether `M6502_CYCLES` may run events itself.

## Related

- 0161: the loop hook.
- 0167: tail `jmp`s get a loop hook with a wrong count.
- 0165: separate read and write memory macros (write timing).
