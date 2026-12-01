---
title: Name the two routine concepts: routine start and 64tass scope start
status: open
priority: low
labels: cleanup
---

Architecture review, step 6 of 6.

"Routine" and "local" have about five definitions:
- `cross_references.referrerAddress`: back to the nearest label not `local`, past inline data and `alwaysTaken`;
- `memory_map.startsRoutine`: `label.local`;
- `result_writer.scopeStarts` and `reportDuplicateLabels`: `name.startsWith('_')`, so auto `lXXXX` labels, which are
  `local`, still open a 64tass scope;
- `c_writer.findRoutines`/`layout`: a non-local label, forced starts, fall-through;
- `viceLabels`: neither `auto` nor `local`.
`Label.local` mixes "named `_`" with "an auto label on a branch target no `jsr` calls".

Cost: "called by X" in the .asm and the C's function names can split the code differently, and changing one means
knowing all the others.

Wanted: "routine start" (cross-references, map, .vs, C's seed) and "64tass scope start" computed once each, as
facts, and the label flags split so each means one thing.

Done when: each concept has one definition and the snippets are unchanged, or the closing note explains each
difference.
