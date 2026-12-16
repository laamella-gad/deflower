---
title: Accept file names with a dash (VICE's snapshot names)
status: open
priority: medium
labels: enhancement
---

VICE names its snapshots `vice-snapshot-<timestamp>.vsf`. Deflower can't take such a name, neither on the
command line nor on a `deflower` line:

```
$ deflower --init vice-snapshot-20261122174230.vsf
Bad options for vice-snapshot-20261122174230.vsf: expected a range, at or the end of the line, found '-'
```

The same happens for `--dump`, `--find` and `--strings`. The command line parses the file name with the `.flo` grammar,
whose `ID` token is `[A-Za-z0-9._?]+` (`flo.ldb:47`), so the `-` starts a range.

Found in Save New York (`~/dev/salve_rio/re`): every snapshot had to be copied to a plain name (`game.vsf`) before
the first look at it. It is the very first step of every disassembly from a snapshot, and the error doesn't say what
to do.

Done when:
- On the command line the first argument is taken as the file name as it is, before the options are parsed.
- In a `.flo` file a name with `-` works on `deflower`, `load` and `include` lines. It could be its own token after
  those words, or a quoted name, which [0127](0127-file-paths-in-flo-lines.md) would need anyway for directories.
- Until then, the error says "file names can't contain '-': rename or copy the file".
