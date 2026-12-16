---
title: C output: a jmp ($xxff) target isn't a routine
status: done
labels: bug
---

`findCode` (`c_writer.nim:304-307`) reads the vector with `wordAt` instead of `pointerHighByte`, so the real
target (high byte from $xx00) isn't in `<binary>_goto` and `m6502_untranslated` fires at run time.

Input (`/tmp/claude-1000/-home-danny-IdeaProjects-deflower/e1a59f17-706b-4e4f-b3b2-5a62ac23751d/scratchpad/cw/`): `jmp ($c1ff)` with $c1ff = $00, $c100 = $c2, and unlabelled code at $c200.

Found by a code review; reproduced.

Done when: the target comes from `pointerHighByte`, with a C snippet.

## Closing note

`findCode` reads the vector's high byte from `pointerHighByte`. Snippet: `c/jmp-page-end.txt`.
