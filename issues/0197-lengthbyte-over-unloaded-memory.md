---
title: A [lengthbyte] text array that runs past the loaded memory doesn't reassemble
status: done
labels: bug
---

`$c0a5 screencode[lengthbyte]` with a length byte of $fb and only 5 characters loaded: the warning says "the
image doesn't load $c0ab-$c1a1, printed as virtual", but `textDirectiveFor` (`result_writer.nim:493-494`) still
prints `.ptext $7f, $a4, "R>", $d1`, whose length byte assembles as $05. Verify: `differ $c0a5 expected $fb
got $05`. The unloaded split is in `subject.nim:821-838`.

Found by a code review's fuzzer (7 seeds); inputs in `/tmp/claude-1000/-home-danny-IdeaProjects-deflower/e1a59f17-706b-4e4f-b3b2-5a62ac23751d/scratchpad/fz/`.

Done when: such an array prints its length byte explicitly (`.text` with the byte), or is an error like the
`[until]` case; a snippet covers it and verify gives 0 differ.

## Closing note

Made it an error, like the `[until]` case: `screencode[lengthbyte] at $c001 holds 251 elements, past memory the image doesn't load` (only a name on an included line, nothing for a `virtual` one). README says so. Snippet: `short/invalid/lengthbyte-past-loaded.txt`.
