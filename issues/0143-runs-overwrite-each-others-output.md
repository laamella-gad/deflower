---
title: Runs of the same file, and .flo files in one directory, overwrite each other's output
status: done
labels: bug
---

Each run writes `out/<binary without extension>.asm` and `.map`, and each `.flo` file clears `out/` first. Both lose
output without a warning:

1. Two runs of the same file in one `.flo`: the second run's `.asm` replaces the first's. In Save New York the
   graphics exports were three runs, two of them on `game.vsf` (`$4000-$8000` for the VIC bank, `$c300-$c4f0` for the
   fonts). Only the last `out/game.asm` survived.
2. Two `.flo` files in one directory: `game.flo` (the disassembly of `game.vsf`) and `graphics.flo` (exports from
   `title.vsf` and `game.vsf`). Running `graphics.flo` deleted `game.flo`'s exports and replaced `out/game.asm` with an
   export run's listing. Running `game.flo` again deleted the graphics.

The workaround: a subdirectory for `graphics.flo`, with symlinks under other names (`play.vsf`, `fonts.vsf` →
`../game.vsf`) (`~/dev/salve_rio/re/graphics`).

Done when:
- Runs whose output names collide get distinct names, e.g. `out/game.asm` and `out/game_2.asm`, or a name taken from
  the part (`out/game_c300.asm`). Or an optional `as <name>` on the `deflower` line, which also helps the `.map` and
  the verify lines tell them apart. At least a warning when a run overwrites another run's output.
- A `.flo` file clears only what it wrote last time, or writes to `out/<flo name>/`. Either way a second `.flo` file
  in the directory keeps its output. `README.md` says which.

## Closing note

Solved by the merge of the Nim line: each `.flo` file writes into its own `<flo name>_out/` (`game.flo` into
`game_out/`), so `.flo` files in one directory keep each other's output, and two runs in one `.flo` file that would
write the same `.asm` are an error that says to give each a `.flo` file of its own. `README.md` says so.
