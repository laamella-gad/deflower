---
title: C output: include the exported .bin/.prg files instead of repeating their bytes
status: done
labels: enhancement
---

## Goal

A data line with `export <file>.bin` (or `.prg`) writes its bytes to `<flo name>_out/<file>` and the `.asm` includes
them with `.binary`. The C output (issue 0158) ignores that: `writeImage` writes every loaded byte that isn't
virtual as hex in the `.c`, exported regions too. The C should include the same files, so a charset or a sprite set
is one file the port can also edit or replace, and the `.c` stays readable.

## Findings

Raid on Bungeling Bay (`~/dev/raidbb`): `raidbb.flo` exports 10 regions, 11071 bytes together (charset, hiscore,
load screen, depacker, drive code, ...). In `raidbb_out/raidbb.c` those bytes appear again as array lines, inside
the segments of the memory around them.

## Proposal

- `writeImage` splits the segments at each export region: the region is a segment of its own, its array filled from
  the file, the memory around it the usual hex arrays. `<binary>_segments` keeps listing them in address order, so
  `m6502_load` doesn't change.
- A `.prg` export skips its 2-byte load address.
- A comment on the segment names the `.flo` line's label and the file.

## Open questions

- How the C reads the file:
  - C23 `#embed "charset.bin"` in the array's initializer (`static const m6502_byte raidbb_charset[] = {
    #embed "charset.bin" };`). gcc has it from 15, clang from 19. oscar64 has an `#embed` of its own, not C23's:
    `#embed <size> <offset> "file"` (oscar64.md, "#embed"), so a `.prg` there is `#embed 2048 2 "charset.prg"`,
    while C23 skips the header with a parameter that gcc and clang spell differently (`gnu::offset(2)`,
    `clang::offset(2)`). That's an `#ifdef __OSCAR64C__` per export, or two spellings.
  - Or a generated `<file>.h` next to each export, holding the bytes as hex, that the `.c` `#include`s: works with any
    compiler, but repeats the bytes in a second file.
  - Or both: `#embed` under `#if __has_embed(...)` / `__STDC_VERSION__ >= 202311L`, with the `.h` as the fallback.
- Whether a port is better served by loading the files at run time instead (`m6502_load_file`), which oscar64 can't
  do the same way.

## Related

- 0158: the C output.
- The `.flo` format's `export` (`ExportRegion`, `bytesOf`).

## Closing note

Done: `writeImage` makes each exported region (not virtual) a segment of its own, in address order with the rest,
split at the 16K segment limit like the others. Its array reads the file under oscar64,
`#embed <size> <offset> "font.prg"` (the offset skips a `.prg`'s load address), and `#include "font.h"` elsewhere:
gcc 13 and clang 18 here have no `#embed`, and C23's would need a third spelling. The run writes the `.h` next to
the export, its bytes as C (`<stem>.h`; `<stem>_prg.h` when two exports share a stem, `_<part>` for a split one).
The snippet test shows `.h` files as text. Snippet `c/exported-files.txt`. On raidbb the 10 exports' arrays read the
same under oscar64 (`#embed`) as under gcc (`.h`).
