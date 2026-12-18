---
title: Read the CPU and VIC-II modules of VICE 3.10 snapshots
status: done
labels: bug
---

`--init` and `--dump <file.vsf> vic|colour` read nothing from an x64sc snapshot of VICE 3.10 (r46417):

```
; CPU state unknown:  isn't read
; video unknown:  isn't read
```

```
$ deflower --dump game.vsf vic
game.vsf has no VIC-II module, or one of another version than 1.3
```

The modules are there, under other names and versions:

| Module | Deflower reads (`vicevcf.nim:113`, `:124`) | VICE 3.10 x64sc writes |
| --- | --- | --- |
| CPU | `MAINCPU` 1.1, 1.3, 1.4 | `MAINC64CPU` 1.5 |
| VIC | `VIC-II` 1.3 | `VIC-IISC` 1.4 |

The empty name in "unknown:  isn't read" comes from `unread(...)` (`initializer.nim:218`, `:432`), which finds none of
the modules it is given and prints an empty list.

Found in Save New York (`~/dev/salve_rio/re/game.vsf`, a cartridge game). Without the VIC data `--init` couldn't say
that the game uses VIC bank 1 with a bitmap at `$6000`, and the PC/IRQ facts were missing, so they had to be worked
out from the code.

`$01` in the same skeleton showed as `$01 = $00: BASIC in, KERNAL in, I/O in`. The game had cleared `$00` (the data
direction register) as well, so all port lines are inputs and read high. It would help if the line said that: "`$00 =
$00`: all inputs, reads as `$37`". (VICE keeps the port's real state in the CPU module, which is the module that
isn't read now.)

Done when:
- `MAINC64CPU` 1.5 and `VIC-IISC` 1.4 are read: their layouts from VICE's sources (`src/maincpu.c`,
  `src/vicii/vicii-snapshot.c` of 3.10), checked against a 3.10 snapshot in the tests.
- `--dump vic` / `colour` work on them, and the error names the module and version it found.
- `unread` prints the names it looked for when none is there ("MAINCPU/MAINC64CPU not found").
- The `$01` line accounts for the data direction register.

## Closing note

`Snapshots` reads `MAINC64CPU` 1.5 like `MAINCPU` 1.4 (the clock, then the registers) and `VIC-IISC` 1.4 like x64sc's
`VIC-II` 1.3 (the model byte, the registers, the colour RAM at 761), from VICE 3.10 r46417's `mainc64cpu.c` and
`viciisc/vicii-snapshot.c`. `tests/resources/vice310/` has a snapshot x64sc 3.10 wrote of a small program
(`vice310.asm`: a bitmap at `$6000` in VIC bank 1, a raster interrupt, sprite 0), with `info/`, `init/` and `dump/`
snippets on it.

What isn't read now says why (`Snapshots.unreadReason`): "VIC-II 1.1 isn't read" for another version, "no MAINCPU or
MAINC64CPU module" for none, in the skeleton, `--info` and the `--dump vic`/`colour` error. The skeleton's `$01` line
gives `$00` too when it makes a banking line an input: `$01 = $00 ($00 = $00, its inputs read high): BASIC in, ...`.
