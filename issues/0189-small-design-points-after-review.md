---
title: Small design points from the code review
status: open
priority: low
labels: cleanup
---

- `writeAssembly`: the .asm has no final newline (the .map and .vs do).
- `look.dumpRegisters` repeats `vicModule` with its error message instead of calling it.
- `memory_map.mapLines` finds where to insert its extra lines by parsing hex back out of its own output
  (`parseHexInt(result[i][1 .. 4])`); `range` prints the end $10000 with 5 digits (`$ffff-$10000`).
- `verifier.breakdown`: `area.plain or area.dataType == dtUnknown` - untyped areas are always plain.
- Loop arrays (0113): with `ZeroPageX`/`ZeroPageY` the suggested range runs past $00ff though the 6502 wraps;
  `inx; cpx #0; bne` (256 iterations) is skipped.
- flower: `machine.run` checks `brk` and the instruction size on `m.ram[pc]` rather than the bus (matters only with
  the PC in I/O); a snapshot's raster starts at line 0 rather than its own line.

Done when: each is fixed or dismissed in a sentence.
