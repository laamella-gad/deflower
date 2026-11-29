---
title: Failed to parse VICE snapshot .flo file: unexpected '-' at line 14
status: done
labels: bug, parser
---

When processing a VICE snapshot `.flo` file, the parser fails with:

```
Failed to parse vice-snapshot-20261105081036.flo:
line 14: expected at, from, size or the end of the line, found '-'
```

The error occurs at line 14 of the `.flo` file when the parser encounters a `-` character.
Support `-` in a filename unless this breaks the grammar.
See if more common filename characters are not supported.
## Closing note

A new `FILE` token in `flo.ldb`: an unquoted name with a `.` in it may also
hold `-`, `+` and `~`, as a `PATH` (with a `/`) now may too. Without a `.` it
would take a decimal range like `10-20`; ID still wins on a tie, so a label
with a dot stays a label. `export` takes such a name too (`exportName`).
A name with `-` and no `.` or `/` gets its own error: "a file name with '-'
needs a '.' or '/' in it, or quotes".

Other common characters (spaces, brackets, commas, `'`, `&`, `!`, `@`) stay
quotes-only: spaces, brackets and commas clash with the grammar, the rest
are rare, and quotes handle them all. Snippets
`short/file-name-characters.txt` and `short/invalid/unquoted-file-names.txt`.
