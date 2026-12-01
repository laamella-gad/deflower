---
title: A malformed .vsf gives a stack trace instead of an error
status: open
priority: medium
labels: bug
---

Only `--info` catches `VcfError`. These exit 1 with a stack trace on a bad or truncated snapshot:
- `--dump bad.vsf vic`, `--dump trunc.vsf $0-$10`
- `--strings bad.vsf`
- `--init trunc.vsf`
- a `.flo` whose `deflower` line names a truncated .vsf (`runner.nim:148` catches only `StateError`)

Where: `deflower.nim:34-41`, `look.nim`, `runner.nim`.

Found by a code review; reproduced.

Done when: each prints one error line (exit 2 for the look flags and `--init`, a run error for a `.flo`), with
snippets on a truncated .vsf.
