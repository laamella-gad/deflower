---
title: A data line that runs past $ffff crashes the run
status: done
labels: bug
---

`annotate` (`subject.nim:820-845`) registers each element without checking that it ends by $ffff, and
`registerArea` (line 354) dies with `IndexDefect: index 65536 not in 0 .. 65535`. Under `--watch` it kills the
watcher, which only catches `CatchableError`.

Crashing lines:
- `$ffeb-$10001` (the parser takes an end above $10000)
- `$ffeb word[11]`
- `$ffff word w`
- `$3fff word w` inside a `$c000 virtual {` block: the block check only tests the start address

Found by a code review; reproduced.

Done when: each is a line error (e.g. "runs past $ffff"), and a snippet in `short/invalid/` covers them.

## Closing note

`Subject.annotate` checks the end of a data line once its element count is known: a line that runs past $ffff, also from a block's base, is the error `<type> <name> at $xxxx runs past $ffff`. Snippet: `short/invalid/data-past-ffff.txt`.
