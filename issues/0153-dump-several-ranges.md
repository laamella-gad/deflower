---
title: --dump takes only one range
status: done
labels: enhancement
---

```
deflower --dump p01.prg at '$5000' '$5023-$5126' '$5b2f-$5b38'
```

fails with "Wrong arguments for --dump: ...". After a `--verify` run lists several gaps (The Magic Candle's p01 had six, p02 nine), each needs its own `--dump` run, with `at` and the file repeated each time.

Done when `--dump` accepts several ranges and prints them one after another, with a blank line or a header line between ranges, so all the `gap` lines of a run can be pasted at once. README updated.

## Closing note

`--dump`, `--find` (after `in`) and `--strings` take any number of ranges (`look.ranges`), each listed on its own with a blank line between the lines of two ranges; a range without lines adds none. An argument may hold several ranges, and a `gap` word in front of one is skipped, so a verify report's gap lines paste in one quoted argument. Snippets `dump/several-ranges.txt`, `find/several-ranges.txt`, `find/in-without-range.txt` and `strings/several-ranges.txt` (was `too-many-arguments.txt`), and a test in `tests/test_command.nim` for the pasted lines.
