---
title: refers can't name a modified immediate operand
status: done
labels: enhancement
---

The Magic Candle fast loader (`~/dev/magic_candle/re/engine/fl.flo`): `$c33e sbc #$32` in the receive loop; `fl_load` stores `($d011 & 7) + $2f` into `$c33f`, the immediate, before each load.

Deflower prints `sbc #$32 ; operand set by fl_load_send_name_byte` (good). Since 0168 replaced `selfmod` with `refers`, a `refers` line there is still an error:

```
Refers line at $c33e: no instruction with an address operand or address setup there
```

So the operand can't be named, and the `sta $c33f` in `fl_load` prints as a bare address instead of a name like `receive_raster_compare`. The value isn't an address, so a `refers` to a label (printed `label + distance`) doesn't fit; what's wanted is a name for the operand byte itself, the target of the stores.

## Decided (2026-11-29)

A plain label line on the operand byte already names it: `$c33f receive_raster_compare` prints `sta receive_raster_compare`, `; written by: ...` and `receive_raster_compare = $c33f` after the `sbc`, with the immediate kept as a number. No new `refers` syntax. What remains: a label on an instruction's operand byte prints relative to the instruction, `receive_raster_compare = * + 1`, everywhere. The define then goes above the instruction (after it, `*` is the next one), and README documents naming a modified immediate this way.

Done when: a `refers` line with a name of its own on an instruction with a modified immediate operand names the operand byte (`$c33e refers receive_raster_compare` prints `receive_raster_compare = * + 1` on the instruction), the immediate keeps printing as a number, and the stores to `$c33f` use the name. Snippet test.

## Closing note

No new syntax: a plain label line on the operand byte names a self-modified immediate. `result_writer.printOperandDefines` now prints every label on an instruction's operand bytes above the instruction, relative to it, `name = * + 1` (or `+ 2`), with its comment and cross-references, instead of `name = $addr` after it. mpu6502's source parser reads `*` in an expression as the address of the line (an unnamed label there), as 64tass does. The large snippets' defines on operand bytes moved accordingly. Snippet `short/modified-immediate-name.txt`; README documents naming a modified immediate this way.
