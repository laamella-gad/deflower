---
title: selfmod can't name a modified immediate operand
status: open
priority: low
labels: enhancement
---

The Magic Candle fast loader (`~/dev/magic_candle/re/engine/fl.flo`): `$c33e sbc #$32` in the receive loop; `fl_load` stores `($d011 & 7) + $2f` into `$c33f`, the immediate, before each load.

Deflower prints `sbc #$32 ; operand set by $c2cc` (good), but a `selfmod` line there is an error ("not on an instruction with an address operand"), so the operand can't be named, and the `sta $c33f` prints as a bare address instead of a name like `receive_raster_compare`.

Done when: `selfmod` on an instruction with an immediate operand names the operand byte (`$c33e selfmod raster_compare` prints `raster_compare = * + 1` on the instruction, or `label + 1`), and the stores to it use that name. Snippet test.
