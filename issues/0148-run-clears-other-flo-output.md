---
title: Write each .flo file's output to a directory of its own, <flo name>_out/
status: done
labels: enhancement
---

A run clears `out/` next to the `.flo` file and writes into it (`runner.run`: `removeDir(basePath / "out")`, then `createDir`). That is by design (README, "Each run writes into `out/` next to the `.flo` file, which is cleared first"), so no stale `.asm`, `.map` or exported file of a renamed binary or a removed `export` stays behind. But it assumes one `.flo` file per directory, and `out/` is shared by every `.flo` file in it. The Magic Candle (`~/dev/magic_candle/re`):
- `b1.flo` and `beg.flo` are two programs in one directory: `deflower beg.flo` deletes `out/b1.asm` and `out/b1.map`, and the other way round.
- `re/engine/com.flo`, `mod.flo`, `rem.flo` sit next to `engine.flo`: running `com.flo` deletes `out/su0.asm` of the engine, which takes much longer to make and which someone else was reading.
- `re/overlays/` holds about 240 `.flo` files, one per overlay, worked on by several people at once.

[0010](0010-second-deflower-wipes-annotations.md) keeps the `deflower` lines of one `.flo` file from deleting each other's output; files of other `.flo` files are not covered.

## Design

The output directory is named after the `.flo` file: `game.flo` writes into `game_out/` next to it, which a run clears as `out/` is now. Each `.flo` file owns its directory, so clearing it touches nothing else, and stale files still go.

- `.flo` file name without its extension, then `_out`: `game.flo` → `game_out/`, `p15.flo` → `p15_out/`.
- Inside, nothing changes: `game_out/<binary>.asm`, `.map`, the exported files.
- Messages name the new directory: `Writing game_out/game.asm`, `Verify game_out/game.asm: ...`, `failed, game_out/ unchanged`.
- `.gitignore`: `*_out/` instead of `out`.
- The `.flo` files of the tests' large snippets and of existing projects get a new output directory; an old `out/` is left alone (not deleted: it may hold another tool's files), and could be mentioned once in the README's notes.

## Open questions

- Whether a run should mention a leftover `out/` next to the `.flo` file once, or say nothing.
- `--watch`'s status line (`failed, out/ unchanged`) and the `export` error ("goes into out/") name the new directory; nothing else in `--init` or `--watch` changes.

## Done when

- `deflower game.flo` writes only into `game_out/`, and running another `.flo` file in the same directory leaves it alone; a snippet or unit test with two `.flo` files in one directory.
- README, `help.txt`, CLAUDE.md and every message name `<flo name>_out/`.

## Closing note

A `.flo` file's runs write into `<flo name>_out/` next to it (`runner.outputDirectoryName`, set as each `Subject.outputPath` in `configure`), which `run` clears and recreates as it did `out/`. `.flo` files in one directory no longer touch each other's output. Messages, `--watch`'s `failed, game_out/ unchanged`, README, `help.txt` and CLAUDE.md name the new directory, and `.gitignore` has `*_out/` (and still `out/`, for the old directories). An old `out/` is left alone, without a message; the README says to delete it by hand. Test: `tests/test_paths.nim`, two `.flo` files in one directory. The snippets' expectations changed only in the directory name (`test_out/`, and the large snippets' `<flo name>_out/`).
