---
title: The gap fact "indexed operand just below" only fires right next to the gap
status: done
labels: bug
---

In `gapFacts` (`verifier.nim:95-98`) `below` is cleared as soon as an address between the target and the gap
isn't a gap. Gaps are maximal, so `start - 1` is never one, and only `target == start - 1` matches; `indexReach = 8`
is dead. README, CLAUDE.md and issue 0108 promise up to 8 below with only the neighbour in between.

Input (`/tmp/claude-1000/-home-danny-IdeaProjects-deflower/e1a59f17-706b-4e4f-b3b2-5a62ac23751d/scratchpad/g1/`): `lda $c010,x` with `$c010 byte[2] table` and the gap $c012-$c020. Got `gap $c012-$c020 ;
after byte table; no references`, expected `read by $c000 (lda $c010, x)`. `short/gap-facts.txt` only tests the
adjacent case.

Found by a code review; reproduced.

Done when: the bytes in between may belong to the target's own area, and a snippet has a gap two or more bytes
above the indexed base.

## Closing note

Between the indexed base and the gap there may now be the rest of the base's own array as well as gap bytes. Snippet: `short/gap-facts-indexed-below.txt`.
