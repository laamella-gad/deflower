---
title: An explicit analysis pass list with declared inputs and outputs
status: done
labels: cleanup
---

Architecture review, step 4 of 6 (after 0208).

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
  warnings (`runner.nim:124`, issue 0179).

Wanted: `runner.analyse` lists every pass, one line each saying what it reads and writes; `resolveRefersNames` and
`findZeroPagePointers` as passes of their own; `operandWriters` computed once and reused by `undecideSelfModified`;
c_writer returning its warnings; the 64tass scope starts computed as a fact (see 0211) instead of by a trial write.

Done when: the pass list reads top to bottom as the pipeline, and the snippets are unchanged.

## Closing note

`runner.analyse` now lists the passes, one line each with a comment of what it reads and writes:

1. `analyseCodeFlows`: code entries, annotations -> instruction areas, auto labels, the banked flow targets in
   `usedBanked`, `operandWriters`.
2. `findZeroPagePointers`: `(zp), y`/`(zp, x)` operands -> `zeroPagePointers` (no longer inside `findAddressSetups`).
3. `findAddressSetups`: instructions, addr areas, zero-page pointers -> `low/highByteSetups`, labels.
4. `resolveRefersNames`: refers lines, labels, setups, `operandWriters` -> `refers`, `refersDefines` (no longer inside
   `findSelfModifications`).
5. `dropSelfModifiedAutoLabels`: what is left of `findSelfModifications`, the auto labels only a self-modified operand
   made.
6. `warnUsedSkeletonRanges`.
7. `dropUnusedIncludes`.
8. `markUsedBankedNames`: the banked names a refers line, an .addr value or an address setup prints -> `usedBanked`.
9. `duplicateLabelErrors`.
10. `findScopeStarts`: -> `Facts.scopeStarts`, without a trial write.
11. `localLabelErrors`: reads `Facts.scopeStarts`.

Deviations:
- `operandWriters` can't be computed once before the tracing ends: each rerun of the tracing (after undecided
  branches) adds code. One function, `subject.findOperandWriters`, does the scan; the tracer calls it after each
  rerun, and the table of the last one, for the code that stays, becomes `Facts.operandWriters`, which the later
  passes reuse. So there is one scan per rerun and none after the tracing.
- `usedBanked` is filled in two places instead of three: the tracing keeps marking the flow targets (a jmp
  indirect's destination and a hidden instruction's branch aren't operands the later passes see, so recomputing them
  would need the tracer's knowledge), and `markUsedBankedNames` does the refers names and the values, after
  `dropUnusedIncludes`, since a value prints a banked name only where the RAM has no label left. Nothing reads
  `usedBanked` before the output.
- The C writer is split into `layoutC` (routines, names, stack use, live flags), which returns its warnings in
  `CWriter.warnings`, and `writeC`, which writes the text when the files are written. The runner prints those
  warnings sorted with the others, so the output order is unchanged.

For 0211: `findScopeStarts` decides where a label prints as `label:` with `printsLabelLine`, which follows `write`'s
layout (an instruction's or virtual element's first byte, an exported region's start, data that doesn't carry on
the address before it); it was checked to give `write`'s scope starts on every snippet before the trial write was
removed. It still uses `name.startsWith('_')`, not `Label.local`, as 0211 describes.

