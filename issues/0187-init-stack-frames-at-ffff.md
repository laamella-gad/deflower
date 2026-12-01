---
title: --init's stack frames print $ffffffff for a word at $ffff
status: open
priority: low
labels: bug
---

`returnFrames` (`initializer.nim:246-249`): a word $ffff on the stack, with $20 at $fffe and the KERNAL out,
prints `after the jsr $ffffffff`, because `word(back + 1)` returns -1 into `h()`. Also, `top of stack as a jsr
return address` prints $0000 when the word isn't loaded.

Found by a code review; not reproduced, read from the code.

Done when: an unreadable word is left out of the frame, with a check (or the review shows it can't happen).
