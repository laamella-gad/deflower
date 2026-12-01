---
title: flower prints `from $ffffffffffffffff` for a .vsf without --run
status: done
labels: bug
---

`a.start` stays -1 for a snapshot (`flower.nim:94-97`), and the report prints it (`flower.nim:154`).

Input: `./flower tests/resources/1nvader_snap/1nvader_snap.vsf --limit 10`. No flower snippet loads a .vsf.

Found by a code review; reproduced.

Done when: the report prints the snapshot's PC, with a flower snippet on a .vsf.

## Closing note

`load` sets `a.start` to the snapshot's PC when there is no `--run`, so the report says `from $4395`. Flower snippets can now name a file in `tests/resources` as the first argument (copied into the test directory; the dump is compared with that file's memory). Snippet: `flower/snapshot.txt`.
