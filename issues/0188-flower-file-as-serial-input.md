---
title: flower: feed a file to the KERNAL's byte input (acptr, chrin), so a program's own loader can unpack it
status: open
priority: medium
labels: enhancement
---

## Goal

Many games load their files with their own loader, which unpacks or decodes the bytes as they come in from the
drive. The file on the disk image is then not what ends up in memory. Running the game's loader over the file is
the way to get the real data, without a VICE snapshot per file. flower (issue 0096) can run the loader, but a
KERNAL call returns at once without a byte, so the loader reads nothing.

flower could take a file and hand out its bytes through the KERNAL's serial byte input: `acptr` (`$ffa5`, and its
ROM entry `$ee13`), `chrin` (`$ffcf`) and `getin` (`$ffe4`), with the status in `$90` as the KERNAL sets it (`$40`
EOF after the last byte, `$42` when read past the end).

## Findings from Raid on Bungeling Bay (`~/dev/raidbb`)

- The game's files `01`-`09` are packed and loaded by `fastload` (`fastload.flo`, `$1000`). The loader reads its
  bytes either from its own fast serial routine or from `talk`/`tksa`/`acptr`. `fastload_entry` picks one by
  patching `jsr` (`$20`) or `bit` (`$2c`) into the call sites `$10b2`/`$10b5` (block header) and `$119c`/`$119f`
  (stream).
- `tools/unpack.py` unpacks them outside Deflower, in a Python 6502 emulator: the game's RAM from `raidbb.vsf`, the
  loader at `$1000`, the four call sites patched for the KERNAL path, `$90` = 0, `$01` = `$37`, start at `$10b0`
  with a return address to stop on, and `acptr` hooked to return the file's next byte. The results
  (`disk/mem01.bin`-`mem09.bin`) are the ending scene, the game charsets and the newspaper pages. This is the last
  thing the project runs outside Deflower.
- Needed besides the byte input:
  - Pokes before the run (the call-site patches, `$90`, `$01`), or a way to start the loader so that it patches
    them itself.
  - Stop when the loader returns: flower's "returned to BASIC" stop works for a run started from a SYS, the loader
    here is started at `$10b0` with no caller.

## Proposal

- `--input <file>`: the bytes `acptr`, `chrin` and `getin` return, in order; the status in `$90` as above. The
  report says how many bytes were read, against the file's size.
- `--poke <address>=<byte>[,<byte>...]`, given more than once, applied after loading and before the run.
- A stop when the starting routine returns (`rts` with the stack back where it started), like the return to BASIC.

## Open questions

- Whether `talk`, `tksa`, `untlk`, `setnam`/`open`/`chkin` should check anything (the file name, the device) or
  just return.
- Several files in one run (a loader that loads two files): `--input` more than once, by name from `setnam`?
- The disk image directly (`--disk game.d64` and the name from `setnam`) instead of a file cut out of it.

## Related

0096 (flower), 0185 (interrupts and input: keys and joysticks).
