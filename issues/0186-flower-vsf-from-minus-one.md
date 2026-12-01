---
title: flower prints `from $ffffffffffffffff` for a .vsf without --run
status: open
priority: low
labels: bug
---

`a.start` stays -1 for a snapshot (`flower.nim:94-97`), and the report prints it (`flower.nim:154`).

Input: `./flower tests/resources/1nvader_snap/1nvader_snap.vsf --limit 10`. No flower snippet loads a .vsf.

Found by a code review; reproduced.

Done when: the report prints the snapshot's PC, with a flower snippet on a .vsf.
