---
title: Add an option to get more information from a VICE snapshot
status: done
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

## Closing note

`deflower --info <file.vsf>` (name chosen with the user), in `snapshot_info.info`, run through `look.look`. It prints the
machine, the snapshot format and the VICE version (now read into `Header.viceVersion`, with its revision; unknown
for format 1.x), the CPU registers and flags, `$00`/`$01` with the banking (`snapshot_info.banking`, which
`initializer` now uses), EXROM/GAME, a VIC summary from the new `vic` module ([0130](0130-register-names-in-vic-dump.md)),
CIA1/CIA2 ports and interrupt sources, and the modules read and not read with their versions. Snippets in
`tests/snippets/info/`: a VICE 3.9 snapshot, a format 1.1 one, a `.prg` and an option (both refused).

