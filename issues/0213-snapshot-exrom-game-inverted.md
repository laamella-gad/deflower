---
title: --info prints a snapshot's EXROM and GAME as if 0 were active
status: open
priority: low
labels: bug
---

`--info` prints the cartridge lines of a snapshot's `C64MEM` module as they are stored: `EXROM 0, GAME 0` for a
snapshot without a cartridge (`info/vice310.txt`, `info/snapshot.txt`). `Snapshots.C64Memory` says "0 active,
1 inactive", as VICE's own comment in `c64/c64cart.h:71` does, but VICE stores them the other way round:

- `c64/cart/c64cartmem.c:220`: `export.exrom = ((mode_phi2 >> 1) & 1) ^ 1`, so an 8K game (mode 0) gives
  `exrom = 1`, and a 16K game `exrom = 1, game = 1`.
- `c64/c64mem.c:953`: a reset without a cartridge sets both to 0.
- `c64/c64mem.c:216`: `mem_config` takes them in as they are, 1 for a line that is pulled low.

So a snapshot's 1 is an active line, the reverse of a `.crt` header's, where 0 is active (`Initializer`'s `.crt`
lines are right).

Done when `--info` says what the lines do, like the `.crt` skeleton does ("no cartridge", "8K game", "16K game",
"ultimax"), or at least prints them as the hardware has them; the `C64Memory` comment says what the values mean; and a
snippet covers a snapshot with a cartridge in.
