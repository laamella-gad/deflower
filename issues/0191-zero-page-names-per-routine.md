---
title: Name zero-page locations per routine, where a program reuses them for different things
status: open
priority: low
labels: enhancement
---

Programs reuse zero page: `$fb/$fc` is the source pointer in the copy routine and the screen pointer in the print
routine. Deflower gives an address one label for the whole program, so one of the two names is wrong in each
routine. SourceGen ([0061](0061-investigate-6502bench-features.md)) has local variable tables: names for zero-page addresses
from a code address on, until another table replaces them.

To decide:
- Syntax: a block of names under a code line (`$c000 code copy` followed by `$fb pointer source`), or a range on the
  name line (`$fb addr source in $c000-$c040`).
- Output: 64tass has no redefinable names, so either `routine.source` style names inside a `.block`, or defines with
  distinct names (`copy_source = $fb`) at the top.
- How the cross-references and the map show them.

Done when: two routines using one zero-page pointer each print their own name for it, and the output reassembles.
