---
title: --init recognises a cartridge image in a snapshot
status: open
priority: low
labels: enhancement
---

Save New York (`~/dev/salve_rio/re/game.vsf`) is an 8K cartridge that a crack copies to `$8000-$9fff`. `--init` on the
snapshot gave a skeleton for the whole 64K with `include c64.flo` and `unused_*` ranges in the middle of the game's
variables. The disassembly needed all of this by hand:

- `deflower game.vsf $8000-$a000`: only the cartridge; the rest of RAM is the game's workspace, not program.
- `$8000 addr cart_cold_start`, `$8002 addr cart_warm_start`, `$8004-$8009 ascii cbm80_signature`, and `code` lines
  on the two vectors' targets. Their absence showed as a gap `$8009-$8079`.
- `include c64_io.flo` and `c64_kernal.flo` only. The game uses all of zero page for itself, and `c64.flo` named its
  variables `chrget`, `jiffy_clock`, `io_status`, `basic_line_number`, and so on, through `c64_zeropage.flo`.

Want: when a snapshot (or `.prg`/`.bin` at `$8000`) holds `$c3 $c2 $cd $38 $30` at `$8004` (or `$a004` for a 16K
ultimax-less cart's second half, if wanted), `--init`:
- says so in a comment ("8K cartridge image at `$8000-$9fff`: cold start `$xxxx`, warm start `$xxxx`");
- writes the header lines and the two `code` lines;
- proposes the part `$8000-$a000` (or `$8000-$c000`) on the `deflower` line, or writes it as a comment to choose;
- uses `c64_io.flo` and `c64_kernal.flo` without the zero page and system includes, since a cartridge owns zero page.
