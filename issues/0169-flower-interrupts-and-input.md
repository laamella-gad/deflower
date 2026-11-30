---
title: flower: interrupts and input, so IRQ-driven code and key waits get further
status: open
priority: low
labels: enhancement
---

flower's machine (issue 0096) has no interrupts and no input: `$dc01` reads `$ff`, the CIA timers don't count, no
raster or timer IRQ is raised. Code that waits for a key, the fire button or an IRQ runs into the instruction limit,
and the report shows the loop (`reading $dc01`). Raid on Bungeling Bay's reader and intro stop there: the intro is
timed by the KERNAL's 60 Hz IRQ through `$0314`, the reader waits for RUN/STOP.

## Proposal

- A timer IRQ every N cycles (the KERNAL's 1/60 s), through `$fffe` when the KERNAL is out, else through `$0314`
  (the KERNAL's handler not being there, flower would push what it pushes and jump to the `$0314` vector), when the
  I flag is clear. Maybe the raster IRQ too, from `$d012`/`$d01a`.
- Keys from the command line: `--keys <text>` typed one at a time as the program scans the matrix through
  `$dc00`/`$dc01`, or put in the KERNAL's keyboard buffer (`$0277`, `$c6`) for code calling `getin`.
- Stays deterministic: interrupts by cycle count, keys by scan.

## Open questions

- Whether it's worth it, against taking a VICE snapshot at the point wanted.
- How a key press lasts (how many scans) and the RESTORE key (NMI).
