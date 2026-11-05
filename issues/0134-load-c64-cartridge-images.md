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
deflower game.crt bank 0 [roml] [at $8000]
load game.crt bank 0 romh [at $a000]
load game.crt bank 4 at $8000
```

Where:
- `bank <n>` specifies the bank number from the CHIP packets.
- `roml` (default for `$8000-$9fff`) or `romh` (`$a000-$bfff` / `$e000-$ffff`) chooses the 8KB half when banks have separate CHIP packets.
- `at <address>` optionally overrides the load address from the CHIP header.
- `from <offset>` and `size <n>` could optionally slice within the extracted bank payload.

## Tools integration

- `deflower --dump game.crt bank <n> ...`
- `deflower --find game.crt bank <n> ...`
- `deflower --strings game.crt bank <n> ...`

Done when:
- Deflower can open a `.crt` cartridge file on `deflower` and `load` lines without requiring manual external binary carving.
- CHIP container headers are stripped automatically and bank payloads load cleanly at their designated 6502 memory locations.
- Documented in `CLAUDE.md`, `README.md`, and `help.txt`.
