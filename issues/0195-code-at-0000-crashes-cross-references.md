---
title: Code at $0000 without a routine label crashes the cross-references
status: done
labels: bug
---

`referrerAddress` (`cross_references.nim:72-75`) walks back for the routine label; when it reaches $0000,
`address = -1` skips the loop and `subject.peek(-1)` raises `IndexDefect`.

Input: `t.bin` = `a5 10 60` plus zeroes; `deflower t.bin at $0000`, `$0000 code _entry`, `$0010 byte value`
gives `index -1 not in 0 .. 65535`. Any instruction whose walk back reaches $0000 without a non-`_` label does it.

Found by a code review; reproduced.

Done when: the referrer is named by the address (or the local label) instead, with a short snippet.

## Closing note

`referrerAddress` doesn't look back past $0000 for the untraced bytes after an always taken branch, so an instruction there without a routine label is named by its address (`read by: $0000`). Snippet: `short/code-at-zero.txt`.
