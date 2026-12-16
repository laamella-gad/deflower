---
title: Split Subject by lifetime: image, model, facts, tracer state, diagnostics
status: done
labels: cleanup
---

Architecture review, step 3 of 6 (after 0207).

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

## Closing note

Split by moving fields; the snippets are unchanged. subject.nim went from 1044 to 537 lines.

- `image.nim`: `Image` (`bytes`, `loaded`) with `storeAt`, `byteAt`, `wordAt`, `longAt`, `dwordAt`, `isLoaded`,
  `countUntil`, and `memorySize`. `MemoryLocation` lost `data` and `loaded`; `loaders.loadImage` fills an `Image`.
- The model stays on `Subject` itself rather than in a `Model` sub-object: `memory` is read in some 190 places and
  a `subject.model.memory` level would add nothing. Its own fields are the model: `memory`, `codeEntries`,
  `codeLines`, `routines`, `refersNames`, `exports`.
- `facts.nim`: `Facts` (`subject.facts`): `zeroPagePointers`, `callParameters` (was `callComments`, now the names as
  data, joined by result_writer), `hiddenEntries`, `callsByReturnAddress`, `lowByteSetups`/`highByteSetups`,
  `usedBanked`, `operandWriters`, `refers` (`ResolvedRefers`: name and label address, replacing `refersLabels` and
  the partner names resolution wrote back into `refersNames`, which now stays the input) and `refersDefines`;
  `operandModified`. There is no stored routine boundary table to move.
- `diagnostics.nim`: `Diagnostics` (`errors`, `warnings`), `Warning`, `warn`.
- flow_analyser's private `Tracer`: the stack, `flowRoots`, `flowSteps`, `suspectFlows`, `decidedBranches` (with
  `DecidedBranch`); none is read outside it. The stack starts as `Subject.codeEntries`, the entries the code lines
  and rta elements give during annotate, in the same order as before; `addPotentialCodeLocation`, `addCallTarget`
  and `addReturnAddress` take the entry list to push onto. `hiddenEntries` and `callsByReturnAddress` are read later
  (c_writer, cross_references, `immediateLoadBefore`), so they are facts.
- runner's `Job`: the Subject and `outputPath`, `basePath`, `outputFileName`. `verify` takes the base path and
  finds exported files next to the .asm; `writeC` takes the output name.
- `flo_lines.nim`: `LineType`, `Annotation`, `DeflowerRun`, `dataType(LineType)`. `ImageFile` went to `loaders`,
  next to `imageFile` and `imageProblem`, so initializer, look and flower no longer import subject.
- `annotator.nim`: `annotate` with the include precedence (unchanged), export regions and `checkBankedCodeEntries`.
- `reportDuplicateLabels` is `result_writer.duplicateLabelErrors`, next to `localLabelErrors`.
