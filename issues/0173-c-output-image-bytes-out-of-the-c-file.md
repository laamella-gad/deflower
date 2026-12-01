---
title: C output: take the memory image from the loaded file, or a file of its own, instead of hex in the .c
status: open
priority: medium
labels: enhancement
---

## Goal

The C output (0158) writes the loaded memory that isn't virtual as `m6502_byte` arrays in the `.c`, with
`<binary>_segments` for `m6502_load`. Since 0164 an exported region comes from its file; everything else, code
included, is still hex in the `.c`. The image is needed (the code reads its tables and patches its own operands
through `MEM`), but as hex in the `.c` it repeats bytes that are already in a file, and buries the C code between
thousands of lines of data.

- When the `deflower` line loads a plain `.bin` or `.prg`, the image *is* that file. The `.c` could read it the
  way 0164 reads exports (oscar64's `#embed <size> <offset> "file"`, else a generated `.h`), so the `.c` holds no
  bytes at all.
- When it loads a snapshot (`.vsf`), there's no file to point at. The image could go to a file of its own next to
  the `.c` (`<binary>_image.bin` and `.h`), so the `.c` is code only.

## Findings

Raid on Bungeling Bay (`~/dev/raidbb`), bytes written as hex in each `.c`:

| `.flo` | loads | hex bytes in the `.c` |
|---|---|---|
| `drivecode.flo` | `raidbb_out/drivecode.bin at $0400` | 163 (`drivecode_0400`, all of it) |
| `depacker.flo` | `raidbb_out/depacker.bin at $0100` | 192 |
| `underio.flo` | `raidbb_out/underio_d000.bin at $d000` | 256 |
| `fastload.flo` | `raidbb_out/fastload.bin at $1000` | 548 |
| `hiscore.flo` | `raidbb_out/hiscore.bin at $4400` | 608 |
| `ending.flo` | `disk/ending01.bin at $4600` | 832 (besides its 3 exports) |
| `crack/intro.flo` | `intro_start.vsf` | 8192 |
| `raidbb.flo` | `raidbb.vsf` | 54268 (besides its 10 exports) |

The first six are files `raidbb.flo` exports, so the bytes are in the project three times: the `.bin`, its `.h` in
`raidbb_out/`, and the hex in the other `.flo`'s `.c`.

## Proposal

- A `deflower <file>.bin|.prg` line: the segments' arrays read that file, at the segment's offset in it
  (`#embed <size> <offset> "<path>"` for oscar64; else a `.h` per segment, or one `.h` for the file and the segments
  pointing into it). The path is the `.flo` line's, relative to the `.c`.
- A `.vsf` (or a load with ranges cut out by virtual or exported regions): the rest of the image to
  `<binary>_image.bin` (one file, the segments as offsets into it) plus its `.h`, so the `.c` has no hex.
- Exports (0164) keep working as now.

## Open questions

- Several `deflower` lines in one `.flo` (`disk_files.flo` has 9): one image file per line.
- A `.prg` export repeats the input when another `.flo` loads it: point at the export, or at its `.h`?
- Whether code that nothing reads or writes as data needs its bytes in the image at all. Leaving them out makes
  the image smaller, but a read the analysis doesn't see (a checksum, a copy loop, self-modification through an
  index) would then read zeros. Probably not worth it.

## Related

0158 (C output), 0164 (exported files).
