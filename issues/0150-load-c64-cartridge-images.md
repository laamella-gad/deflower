---
title: Support loading C64 cartridge (.crt) images and banks
status: done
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
load game.crt bank 0 from $2000 size $2000 at $e000
load game.crt bank 4 at $8000
```

Where:
- `bank <n>` specifies the bank number from the CHIP packets.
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

Other cartridge formats should be supported too: https://blog.worldofjani.com/?p=879

## Closing note

Redone from scratch after an earlier attempt (commit 0d3d055) left a broken grammar and stray files; that commit's changes are replaced.

Decisions: no `roml`/`romh` words. `bank <n>` (bank 0 when not given) joins the bank's chips by load address into one block, loaded at its first chip's address or `at`. `from`/`size` pick a part of the block, which loads at the address its first byte's chip gives it, so `bank 0 from $2000 size $2000 at $e000` takes an EasyFlash ROMH and puts it where ultimax mode shows it. A part across chips that don't join up (a ROML at `$8000` and a ROMH at `$e000`) is an error that says to pick one with `from` and `size`.

Other formats: every hardware type comes in the same `.crt` container of `CHIP` packets, so Ocean, Magic Desk, EasyFlash and the rest load the same way, one bank at a time. Deflower doesn't model the bank switching (`$de00` writes and the like). A run loads the banks that show together, with `load` lines for the others.

- `loaders`: `readCartridge` (header and chips; a header length below `$40` is read as `$40`, padding shorter than a packet header after the last chip is ignored), `bankChips`, `crtBytes`; `imageProblem` rejects `bank` on anything but a `.crt`.
- Grammar: `image : file=ID ('bank' bank=number)? ('at' ...)? ('from' ...)? ('size' ...)?`; `bank` is a keyword only there, like `load`.
- `--dump`, `--find`, `--strings` and `--init` take `bank` (`look.takeImage`).
- `--init` for a `.crt` (`initializer.readCartridgeImage`): the hardware type (VICE's names) and title, EXROM/GAME and the banking they give (which picks the includes), the banks, the loaded bank's chips and load range, `CBM80` cold/warm start entries, and the hardware vectors when the load covers `$fffa-$ffff`. Entries outside the loaded memory are left out.
- Tests: `tests/cartridges.nim` writes `.crt` files for snippets (a `.crt` part, a chip per `*=` segment, `; bank <n>` lines) and reads banks for the round-trip check without Deflower's loader. `tests/resources/cartridge/` holds `normal.crt` (8K, CBM80) and `easyflash.crt` (two banks, bank 0's chips at `$8000` and `$e000`). The new snippets are `short/loadcrt`, `short/loadcrtbank`, `short/invalid/{bank-on-prg,crt-chips-apart,crt-no-bank,crt-short-bank}`, `init/crt*`, `dump/crt`, `dump/bank-on-prg` and `find/crt`.
- Documented in README.md (including the grammar), help.txt and CLAUDE.md.
