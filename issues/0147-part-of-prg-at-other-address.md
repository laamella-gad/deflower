---
title: No way to disassemble a part of a .prg at another address, and two runs of one binary overwrite each other's output
status: done
labels: enhancement
---

The Magic Candle fast loader `fl.prg` (`$c000-$ca20`) holds three pieces of 1541 drive code that run at other addresses (`$c79e-$ca20` at `$0300`, `$c47a-$c764` at `$0510`, `$c764-$c79e` at `$0146`). `fl.flo` is included from `engine.flo` (`~/dev/magic_candle/re/engine`).

- `deflower fl.prg at $0300 from $79e size $282` fails: "from and size are for a .bin, not a .prg".
- `export` on a data line of the included `fl.flo` isn't allowed, so the engine run can't write the pieces out either.
- Two `deflower` lines on the same binary in one `.flo` (the load and the save code overlap in drive memory, so they need two runs) both write `out/<binary>.asm`; the second overwrites the first without a warning.

Workaround: the pieces were cut to `re/engine/drive/fl_drive_*.bin` with `dd`.

Done when:
- `from` and `size` work on a `.prg` too, counted from the first byte after the load address, or given as an address (`from $c79e`), with `at` giving the new address.
- Two runs that would write the same `out/` file are an error, or the output name can be given (`deflower fl.prg ... as fl_drive_load`).
- Snippet tests.

## Closing note

`from` and `size` now work on a `.prg` (`loaders.imageBytes`), on `deflower` and `load` lines and for `--init`, `--dump`, `--find` and `--strings`: `from` is an address of the memory the `.prg` loads, not an offset as for a `.bin` or `.crt` bank, as that is what the disassembly and `--dump` show. The part loads where it is, or `at`. A part outside the loaded range is an error. `deflower fl.prg at $0300 from $c79e size $282` loads the first drive piece.

Two runs of one `.flo` file that would write the same `.asm` are an error (`flo_reader.startRun`); since 0148 each `.flo` file has an output directory of its own, so the drive pieces each get a `.flo` file. No `as` option for the output name. `export` in an included file stays out. Snippets `short/prgpart.txt`, `short/invalid/prg-part-outside.txt` (was `load-from-prg.txt`) and `short/invalid/same-output.txt`.
