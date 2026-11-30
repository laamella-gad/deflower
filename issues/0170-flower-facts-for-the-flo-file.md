---
title: flower: print what the run found as .flo lines
status: open
priority: low
labels: enhancement
---

Issue 0096 listed two uses of running the code: the memory after the run (done: flower's dump) and what happened
during it, fed to the disassembly. flower records the executed ranges, but prints them as a report line only.

## Proposal

flower prints (or writes next to the dump) lines to paste into the `.flo` file that loads the dump:

- `code` lines for the start of each executed stretch that static tracing wouldn't reach: targets of `jmp
  (indirect)`, of `rts`/`rti` dispatch, of self-modified jumps.
- `rta`/`addr` hints for the tables those targets came from.
- The return address of each `jsr` that returned elsewhere than after its operand: inline data (issue 0068) or a
  pulled return address.
- Instructions whose operand or opcode the run changed (issues 0106, 0115).

## Open questions

- How it knows which ones the tracer misses, without running Deflower: print all, or only those reached
  through an indirect jump or `rts`.
- Whether to write a `.flo` include instead of printing.
