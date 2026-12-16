---
title: Write a VICE monitor label file next to the .asm
status: done
labels: enhancement
---

Debugging a disassembly in VICE means reading raw addresses in the monitor. VICE loads labels with `ll "<file>"`
(lines `al C:c000 .start`), and then shows them in its disassembly and breakpoints. SourceGen
([0061](0061-investigate-6502bench-features.md)) writes such a file.

Wanted: each run also writes `<flo name>_out/<binary>.vs` with the run's labels (not auto labels, or with them as an
option), so `x64sc -moncommands game_out/game.vs` starts with the names in place.

Done when: the file is written, its format matches VICE's `ll`, and a short snippet shows it.

## Closing note

Done. Each run writes `<binary>.vs` next to the `.asm` (`memory_map.viceLabels`): `al C:xxxx .name` for each
label of the `.flo` files the output prints and each banked name it uses, in address order. Auto labels and `_`
locals are left out, the locals because they repeat from routine to routine. Every snippet's expectation lists it;
`short/fill-runs.txt` shows the locals left out.
