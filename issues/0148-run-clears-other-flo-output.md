---
title: Running one .flo file deletes the output of every other .flo file in its directory
status: open
priority: medium
labels: bug
---

`run` (`runner.nim`) does `removeDir(basePath / "out")` and `createDir` before writing. The directory is shared by every `.flo` file in the folder. The Magic Candle (`~/dev/magic_candle/re`):
- `b1.flo` and `beg.flo` are two programs in one directory: `deflower beg.flo` deletes `out/b1.asm` and `out/b1.map`, and the other way round.
- `re/engine/com.flo`, `mod.flo`, `rem.flo` sit next to `engine.flo`: running `com.flo` deletes `out/su0.asm` of the engine, which takes much longer to make and which someone else was reading.
- `re/overlays/` holds about 240 `.flo` files, one per overlay, worked on by several people at once.

[0010](0010-second-deflower-wipes-annotations.md) keeps the `deflower` lines of one `.flo` file from deleting each other's output; files of other `.flo` files are not covered.

Workaround: run each `.flo` file in its own scratch directory and copy its `.asm` and `.map` into `out/`.

Done when, one of:
- a run deletes only the files this `.flo` file wrote last time (a list kept in `out/`, or the files named after its own binaries), not the whole directory;
- an output directory per `.flo` file (`out/<flo name>/`), or one given on the command line or in the `.flo` file;

and at least a warning naming other `.flo` files' outputs before deleting them.
