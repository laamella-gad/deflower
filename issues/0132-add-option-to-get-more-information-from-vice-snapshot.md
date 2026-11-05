---
title: Add an option to get more information from a VICE snapshot
status: open
priority: low
labels: enhancement
---

Deflower currently reads VICE snapshot (`.vsf`) files and extracts RAM, CPU state, VIC-II registers, colour RAM, and CIA state (in `vicevcf.nim`). The initializer (`initializer.nim`) uses some of this to annotate the generated `.flo` with code entries, hardware vectors, video state, and interrupt sources.

Add a command-line option (e.g. `--snapshot-info` or similar) that prints a summary of the snapshot's contents without generating a full `.flo` file. This would help with quick inspection of a snapshot before disassembling it.

The summary could include:
- Machine type and VICE version from the header
- CPU state (PC, A, X, Y, SP, status flags)
- VIC-II register dump (screen base, border/background colour, etc.)
- CIA port and interrupt state
- Memory configuration (EXROM, GAME, CPU data/dir)
- List of unread modules with their versions (from `unread()`)

Related:
- [0130](0130-register-names-in-vic-dump.md) — naming VIC registers in dumps
- [0131](0131-failed-to-parse-vice-snapshot-flo.md) — parser error on VICE snapshot `.flo`

Done when:
- A new option is available that prints a human-readable snapshot summary.
- The output covers the key modules listed above.
- Unread modules are listed so the user knows what information was skipped.
