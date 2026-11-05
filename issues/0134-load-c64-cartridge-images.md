---
title: Support loading C64 cartridge (.crt) images and banks
status: open
priority: high
labels: enhancement
---

Deflower currently loads `.vsf` snapshots, `.prg` executables, and `.bin` raw binaries (via `loaders.nim`).

Many Commodore 64 games and multi-load compilations are distributed as cartridge images (`.crt`), notably EasyFlash cartridges (up to 1 MB across 64 16KB banks, mapped into ROML at `$8000-$9FFF` and ROMH at `$A000-$BFFF` or `$E000-$FFFF`), Ocean cartridges, and Magic Desk images.

Today, disassembling a cartridge game requires manually carving `.bin` files out of the `.crt` container. An EasyFlash `.crt` file consists of a 64-byte cartridge header followed by 16-byte `CHIP` packet headers (`CHIP`, packet length, chip type, bank number, load address, ROM size) preceding each 8,192-byte bank payload. Manual file extraction easily slices across bank boundaries and leaves 16-byte `CHIP` headers embedded directly inside executable code or data tables, corrupting the disassembly.

## Proposal

Add native `.crt` container support in `loaders.nim`. Deflower should parse the CRT header and CHIP packets, extract the requested bank payload, and place it at the appropriate address without container headers.

Syntax ideas on `deflower` and `load` lines:

```flo
deflower game.crt bank 0 [at $8000]
load game.crt bank 0 at $a000
load game.crt bank 4 at $8000
```

Where:
- `bank <n>` specifies the bank number from the CHIP packets.
- `at <address>` optionally overrides the load address from the CHIP header.
  - When not specified, the load address from the CHIP bank payload is used.
- `from <offset>` and `size <n>` could optionally slice within the extracted bank payload.

## Tools integration

- `deflower --dump game.crt bank <n> ...`
- `deflower --find game.crt bank <n> ...`
- `deflower --strings game.crt bank <n> ...`

Done when:
- Deflower can open a `.crt` cartridge file on `deflower` and `load` lines without requiring manual external binary carving.
- CHIP container headers are stripped automatically and bank payloads load cleanly at their designated 6502 memory locations.
- Documented in `CLAUDE.md`, `README.md`, and `help.txt`.

## Investigation of other cartridge formats (issue 0134 secondary item)

The blog at https://blog.worldofjani.com/?p=879 describes several additional Commodore 64 cartridge formats:

- **EasyFlash cartridges**: Up to 1 MB across 64 × 16KB banks, bank switching via I/O registers at $DE00. The CHIP packet format is identical to the .crt format (16-byte: CHIP, length, type, bank number, load address, ROM size), so existing `readCrt()`/`crtBytes()` can handle EasyFlash images with minimal changes.

- **Ocean cartridges**: At least 3 different designs using D0-D3 lines to select 8K banks (16 combinations = 128KB). Bank selection is via hardware lines, not programmable I/O.

- **Multicart64/Prophet64/Ultracart128**: Larger cartridges (512KB-256KB) that always require bank switching since the C64 can only see max 16KB of cartridge memory at a time.

- **General principle**: "The C64 can only see MAX 16K of 'cartridge memory' at a time. Therefore accessing more memory is done by changing memory banks." Bank switching is done programmatically (e.g., LDA #bank, STA $DE00) or via hardware lines.

**Decision**: The primary .crt support (CHIP packet parsing, bank selection, load address override) is complete and working. Support for other cartridge formats would require modeling their specific bank-switching schemes. EasyFlash could be added by extending the existing CHIP packet parser (same structure). Full bank-switching emulation for Ocean/Multicart64 is a larger feature addition.

Other cartridge formats should be supported too: https://blog.worldofjani.com/?p=879
