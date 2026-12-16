---
title: Name the two routine concepts: routine start and 64tass scope start
status: done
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

## Closing note

The label flags each mean one thing: `Label.cheapLocal` is a `_` name (set by `newLabel` from the name, banked names
too), `Label.insideRoutine` an auto label on a branch or `jmp` target no `jsr` calls (`addCallTarget` clears it);
`startsRoutine(label)` is neither.

Routine start: `finders.findRoutineStarts`, a pass in `runner.analyse` once the labels are final, fills
`Facts.routineStarts` (instruction starts and hidden entries whose label `startsRoutine`). `cross_references.referrerAddress`,
the map's code runs and the C writer (`findRoutines`, the goto-label namespace in `nameLabels`, the scope prefix in
`layout`) read it. The C writer's extra starts (forced: jumps from another routine, calls, address-taken code, after
`ldx #imm` `txs`; code nothing falls into) stay its own extension on top of that seed, as functions need them and the
.asm doesn't.

64tass scope start: `findScopeStarts` takes the labels that aren't `cheapLocal` where `result_writer.opensLine`
holds, and `write`'s main loop and `printVirtualStretch` decide `label:` versus a define by the same `opensLine`, so
the rule is no longer copied. `localLabelErrors` and `duplicateLabelErrors` read `cheapLocal` instead of the name.
Scope starts and routine starts stay distinct on purpose: an auto `lXXXX` label opens a 64tass scope but doesn't
start a routine, and a data label opens a scope but isn't code.

`viceLabels` isn't a routine notion: it lists the `.flo` labels (not `auto`) that aren't `cheapLocal`.

The snippets are unchanged.
