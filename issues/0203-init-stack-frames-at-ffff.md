---
title: --init's stack frames print $ffffffff for a word at $ffff
status: done
labels: bug
---

`returnFrames` (`initializer.nim:246-249`): a word $ffff on the stack, with $20 at $fffe and the KERNAL out,
prints `after the jsr $ffffffff`, because `word(back + 1)` returns -1 into `h()`. Also, `top of stack as a jsr
return address` prints $0000 when the word isn't loaded.

Found by a code review; not reproduced, read from the code.

Done when: an unreadable word is left out of the frame, with a check (or the review shows it can't happen).

## Closing note

`returnFrames` stops at a word of $ffff (its return address would be $0000) and at a `jsr` whose operand it can't read, and the two "top of stack" lines are left out when their word isn't loaded. No snippet: it would take a hand-made snapshot with that stack; the guards are the check.
