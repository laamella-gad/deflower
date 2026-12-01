---
title: C output: a code entry that is also called loses the flags it returns
status: done
labels: bug
---

`findLiveFlags` (`c_writer.nim:440-442`) makes all flags live at a routine's `rts` only when nothing `jsr`s it
or it is in `addressTaken`. A `.flo` code entry that is also called loses that, though README says a code entry
"leaves all flags read at its rts".

Input (`/tmp/claude-1000/-home-danny-IdeaProjects-deflower/e1a59f17-706b-4e4f-b3b2-5a62ac23751d/scratchpad/cw/`): `setc: sec; rts` with `$c020 code setc`, called by a `jsr` that ignores the result and also
reached through `jmp ($00fb)` followed by `bcs`. The C has `// sec`; gcc stores $00 where flower stores $01.

Found by a code review; reproduced against flower.

Done when: every code line's routine keeps all flags live at its `rts`, with a C snippet.

## Closing note

`Subject.codeLines` records every code line's address; `findLiveFlags` makes all flags live at the `rts` of each one's routine. Snippet: `c/called-code-entry.txt`.
