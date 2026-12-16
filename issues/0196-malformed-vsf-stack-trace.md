---
title: A malformed .vsf gives a stack trace instead of an error
status: done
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

## Closing note

`loaders.readSnapshot` turns a `VcfError` into a `StateError` naming the file (`bad.vsf: Not a VICE snapshot file`), as it does a snapshot of another machine. The command catches `StateError` next to `ArgumentError` for `--init` and the look flags (exit 2), `look` hands it on as an `ArgumentError`, and a run reports it as a run error. Snippets: `short/invalid/broken-snapshot.txt`, `dump/truncated-snapshot.txt`, `dump/truncated-snapshot-vic.txt`, `info/truncated-snapshot.txt`, `init/truncated-snapshot.txt`, `strings/bad-snapshot.txt`, on `tests/resources/broken/`.
