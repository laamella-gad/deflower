---
title: C output: a tail jmp to a lower address gets a loop hook with thousands of cycles
status: done
labels: bug
---

## What happens

0161 puts `M6502_LOOP(address, cycles)` before every backward branch and backward `jmp`, with the cycles of the
instructions from the target up to the jump. A `jmp` to *another routine* that sits at a lower address is a tail
call, not a loop, but it gets the hook too, and its cycle count is the sum over every instruction between the
target and the `jmp`, across all the routines in between:

```c
M6502_LOOP(0x861d, 8792); jt_steer_scroll_velocity(); return; // jmp jt_steer_scroll_velocity
M6502_LOOP(0xc006, 12659); jt_move_object_x(); return;        // jmp (jump table entry)
```

## Findings

Raid on Bungeling Bay (`~/dev/raidbb/raidbb_out/raidbb.c`): 22 hooks on tail jmps, 303 to 12,659 cycles. The real
backward branches inside routines are 176 cycles or less. `hiscore.c` and `ending01.c` have none.

Effect in the PC port (`~/dev/raidbb/port`), which keeps its clock from these counts: one `jmp
jt_steer_scroll_velocity` moves the raster ~140 lines at once, so the raster IRQ for line $0a runs at line ~110 and
the top of the playfield shows the status bar's charset for a frame (flicker while flying). Checked with an IRQ
log (fired line vs compare line) and frame dumps. The port now treats any hook of 256+ cycles as a 3-cycle `jmp`
(`port/port.h`, `TAIL_JMP_HOOK_CYCLES`); with that, no flicker in 2,000 attract mode frames.

## Done when

- A `jmp` whose target is outside the current routine (a call to another function in the C) gets no
  `M6502_LOOP`, or one with the `jmp`'s own 3 cycles.
- Backward branches and `jmp`s inside the routine keep the hook and their loop body's cycles.
- The raidbb output has no hook over ~200 cycles.

## Related

- 0161: the loop hook.
- 0166: calls into other binaries.

## Closing note

`c_writer.loopHook`: a jump or branch back to another routine keeps its `M6502_LOOP`, so a loop across routines
(0162) still has a place for the port to run events, but counts only the jump's own cycles (3 for a `jmp`).
Jumps inside the routine count their loop body as before. The `computed` and `hooks` C snippets show it
(`M6502_LOOP(0xc014, 3); entry(); return;`). raidbb's largest hook is now 176 cycles, a real loop; the port's
`TAIL_JMP_HOOK_CYCLES` workaround can go.

