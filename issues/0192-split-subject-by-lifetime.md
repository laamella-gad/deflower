---
title: Split Subject by lifetime: image, model, facts, tracer state, diagnostics
status: open
priority: medium
labels: cleanup
---

Architecture review, step 3 of 6 (after 0191).

`Subject` has 24 fields (`subject.nim:247-302`) and subject.nim is 1104 lines with the parse and config types, the
memory model, include precedence and post-analysis passes. 5 fields are tracer state only flow_analyser touches
(`potentialCodeLocations`, `flowRoots`, `flowSteps`, `suspectFlows`, `decidedBranches`), 3 are output settings
(`outputPath`, `basePath`, `outputFileName`), about 10 are derived tables added one per issue. `callComments` holds a
preformatted string, presentation in the model.

Wanted, mostly moving fields:
- `Image`: bytes and `loaded`;
- `Model`: areas, labels, comments, banked names, and the inputs `routines`, `refersNames`, `exports`;
- `Facts`: address setups, `operandWriters`, `hiddenEntries`, `callsByReturnAddress`, `zeroPagePointers`, the
  refers resolution, `usedBanked`, routine boundaries;
- a `Tracer` object local to flow_analyser;
- `Diagnostics`: errors and warnings;
- output paths in runner; `Annotation`, `ImageFile`, `DeflowerRun` out of subject.nim; `callComments` as data
  (the parameter names), formatted by the writer.

Done when: subject.nim holds the model and its queries only, and the snippets are unchanged.
