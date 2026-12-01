---
title: Small design points from the code review
status: done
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

## Closing note

- `writeAssembly` ends the .asm with a newline. It glued the next run's header onto the last line in `short/multi.txt`'s expectation.
- `dumpRegisters` calls `vicModule`.
- `mapLines` keeps each line's start next to it instead of parsing it back. `$ffff-$10000` stays: it is the end-exclusive range a `.flo` line takes, as verify's gap lines are.
- `breakdown`: `area.plain` alone (an untyped area always is plain).
- Loop arrays: `cpx #0` with `bne` is 256 iterations, `$00-$ff`; a zero-page indexed range that would wrap past $ff isn't suggested. Snippet: `short/loop-arrays-wrap.txt`.
- flower: `run` fetches the opcode through I/O where it is banked in (`opcodeAt`). The raster stays at line 0 for a snapshot: the VIC-II module's registers are as last written, so its $d012 is the compare line, not the current one, and Deflower doesn't read VICE's raster counter.
