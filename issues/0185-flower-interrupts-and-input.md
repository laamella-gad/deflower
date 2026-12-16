---
title: flower: interrupts and input, so IRQ-driven code and key waits get further
status: open
priority: low
labels: enhancement
---

flower's machine (issue 0096) has no interrupts and no input: `$dc00`/`$dc01` read `$ff`, the CIA timers don't
count, no raster or timer IRQ is raised. Code that waits for a key, the fire button or an IRQ runs into the
instruction limit, and the report shows the loop (`reading $dc01`). Raid on Bungeling Bay's crack stops there: its
document reader waits for RUN/STOP.

## Proposal

- A timer IRQ every N cycles (the KERNAL's 1/60 s), through `$fffe` when the KERNAL is out, else through `$0314`
  (the KERNAL's handler not being there, flower would push what it pushes and jump to the `$0314` vector), when the
  I flag is clear. Maybe the raster IRQ too, from `$d012`/`$d01a`.
- Keys from the command line: `--keys <text>` typed one at a time as the program scans the matrix through
  `$dc00`/`$dc01`, or put in the KERNAL's keyboard buffer (`$0277`, `$c6`) for code calling `getin`.
- Joysticks: directions and fire as the low 5 bits of `$dc00` (port 2) and `$dc01` (port 1) reads, mixed with the
  keyboard matrix as on the real CIA (a pressed key and a joystick bit both pull a line low).
- When a press starts and how long it lasts: a key typed "at once" is read by whatever scans first. A press needs a
  start, after N cycles or when the PC reaches an address (for example `--key runstop@$589d`), and a length in
  scans or cycles, then a release.
- Names for keys without a character: RUN/STOP, RETURN, space, F1-F8, the cursor keys, `←`.
- Stays deterministic: interrupts by cycle count, keys by scan or PC.

## Findings from Raid on Bungeling Bay (`~/dev/raidbb`)

Input alone, without interrupts, would take `main.prg` from load to the game's start (`$48f0`) in one flower run.
Today it takes stage 1 to the limit, then a second run `--run '$6000'` on the dump, which skips the reader and
the intro.

- The crack's reader (`crack/reader.flo`) waits for RUN/STOP (`$589d`): matrix row 7, column 7 (`$dc00` = `$7f`,
  `$dc01` bit 7 low). It then jumps to the intro at `$5200`.
- The intro (`crack/intro.flo`) is timed by delay loops and a raster wait (`$d012` = `$f7`, which flower's raster
  already passes). Its IRQ, the KERNAL timer IRQ through `$0314`, only clicks and checks for a key. Without IRQs the
  intro runs its script to the end (`intro_exit`), then `jmp $6000`, the mover and depacker, which end in
  `jmp $48f0`. A key held too long would skip the intro, which still reaches `$48f0`.
- The game itself scans the matrix through `$dc00`/`$dc01` with its own code, not the KERNAL buffer, and its
  `wait_fire_or_key` (after the score and the newspaper) reads fire on `$dc00` bit 4 (port 2).

## Open questions

- Whether it's worth it, against taking a VICE snapshot at the point wanted.
- The RESTORE key (NMI).
