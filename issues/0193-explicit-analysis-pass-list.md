---
title: An explicit analysis pass list with declared inputs and outputs
status: open
priority: medium
labels: cleanup
---

Architecture review, step 4 of 6 (after 0192).

The pass order is hidden and later passes change what earlier ones made:
- `findSelfModifications` calls `resolveRefersNames` (`finders.nim:206`) and deletes the tracer's auto labels
  (`:212`);
- `findAddressSetups` runs `findZeroPagePointers` inside it (`:63`);
- who writes which operand is scanned twice: `flow_analyser.undecideSelfModified` (`:254`) and
  `findSelfModifications`;
- `usedBanked` is filled in three phases (tracing, `resolveRefersNames`, `dropUnusedIncludes`);
- the analysis ends with a full trial write (`localLabelErrors` → `write(subject).scopeStarts`,
  `result_writer.nim:716`);
- c_writer adds warnings to the Subject while writing (`c_writer.nim:367`), so runner writes the C before printing
  warnings (`runner.nim:124`, issue 0163).

Wanted: `runner.analyse` lists every pass, one line each saying what it reads and writes; `resolveRefersNames` and
`findZeroPagePointers` as passes of their own; `operandWriters` computed once and reused by `undecideSelfModified`;
c_writer returning its warnings; the 64tass scope starts computed as a fact (see 0195) instead of by a trial write.

Done when: the pass list reads top to bottom as the pipeline, and the snippets are unchanged.
