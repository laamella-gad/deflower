---
title: --dump takes only one range
status: open
priority: low
labels: enhancement
---

```
deflower --dump p01.prg at '$5000' '$5023-$5126' '$5b2f-$5b38'
```

fails with "Wrong arguments for --dump: ...". After a `--verify` run lists several gaps (The Magic Candle's p01 had six, p02 nine), each needs its own `--dump` run, with `at` and the file repeated each time.

Done when `--dump` accepts several ranges and prints them one after another, with a blank line or a header line between ranges, so all the `gap` lines of a run can be pasted at once. README updated.
