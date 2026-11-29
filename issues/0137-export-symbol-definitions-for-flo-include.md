---
title: Include a .flo file that starts a run, for its annotation lines
status: wontfix
labels: enhancement
---

A program with a resident engine and many overlays (see 0135) wants the engine's labels in every overlay's `.flo` file. `include` reads another `.flo` file's lines as weak lines, but an included file can't start a run:

```
line 1: an included file can't start a run
```

So `include resident.flo` from an overlay's `.flo` file fails when `resident.flo` disassembles the engine itself.

## Today's workaround

Move the engine's annotation lines into `resident_labels.flo`, without a `deflower` line, and include it both from `resident.flo` (after its `deflower` line) and from each overlay. A rename happens in one place. The cost: the engine's own lines become weak in its own run, and you edit a file other than the one with the `deflower` line.

## Proposal

Let `include` read a `.flo` file that starts runs: skip its `deflower` and `load` lines and take the annotation lines of its first run (or of all its runs?) as weak lines.

This replaces the first version of this issue, generating a symbols file (`--export-symbols`). A generated file goes stale with every edit, and a run's analysed labels include auto labels (`lXXXX`, `dXXXX`) that are noise.

To decide:
- Which runs' lines count when the file has more than one `deflower` line.
- Whether the included file's own includes come along (probably yes, as now).
- What happens to `export` on included data lines (probably ignored, as for any include today).

Done when:
- An overlay's `.flo` file can `include` the engine's `.flo` file and gets its names, without warnings.
- The watcher reruns the overlay when the engine's `.flo` file changes (it watches includes already).
- Snippets, README.md and help.txt.

## Closing note

Rejected (decided 2026-11-29): including a `.flo` file that starts a run, only for its names, is an abuse of `include`. The way to share an engine's names is the one README.md gives since 0151: a names-only file (single-address labels and `banked` lines, as the built-in `_names` files do) that both the engine's `.flo` file and the overlays include, with the `code` lines kept in the engine's own files. The engine's lines are then weak in its own run, which is the workaround's cost and accepted.
