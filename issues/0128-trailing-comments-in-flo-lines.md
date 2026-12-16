---
title: Allow trailing comments on .flo lines
status: done
labels: enhancement
---

A `;` or `#` comment in a `.flo` file must sit on its own line and attaches to the next annotation line. A comment after the annotation is a parse error:

```
$c000 code start ; entry point
```

Short notes next to the line they describe are the natural way to annotate, and the `.asm` output already uses trailing comments.

Done when:
- Any line (`deflower`, `load`, `include`, annotation, `{`, `}`) accepts a `;` or `#` comment after its last part, up to the end of the line.
- On an annotation line the trailing comment attaches to that line, like a comment line above it does. When both exist, decide how they combine (join, or the trailing one wins) and say so in `README.md`.
- Check that `#` inside a line is not mistaken for something else (`#<`/`#>` don't occur in `.flo` lines, but confirm in `src/deflower/flo/flo.ldb`).
- `src/deflower/flo/flo.ldb` changed and regenerated with `nimble flo`; `build` and `describe` in `flo_reader` follow; the grammar copy and the format section in `README.md`, and `src/deflower/help.txt`, are updated.
- Snippets in `tests/snippets/short/` cover a trailing comment on each kind of line, and one in `short/invalid/` if some placement stays an error.

## Closing note

Every statement of `flo.ldb` takes `COMMENT?` before its `NL`; `build` keeps it as `Statement.trailing`. On an
annotation line it joins the comments above it, after them (nothing is lost, so joining beat "the trailing one
wins"); on a `{` line it goes onto the base address with them; on `deflower`, `load`, `include` and `}` lines it is
only a note. `#` is safe: the grammar has no other use for it, and a quoted file name lexes as one `STRING`. An
error message no longer offers "a comment" as a fix: it can end any line. Found on the way: a block's comment was
replaced by the comment of a line at its base address; two own lines on one address now keep both comments
(1nvader_snap's "start-up" comment now prints). The snippet test's own reading of `deflower` lines skips a comment.
New snippet `short/trailing-comment.txt`; no placement stays an error, so no invalid one.

