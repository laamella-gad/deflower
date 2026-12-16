---
title: Text stored with bit 7 set prints as a list of hex bytes
status: rejected
labels: enhancement
---

The Magic Candle stores some messages with bit 7 set on every character: `$d3 $ce $c1 $cb` is "SNAK", and `$c0` ends a string instead of `@`. The game's printer drops bit 7, so the text is ordinary Commodore ASCII plus `$80`. Seen in the V overlays v45, v56 and v61 (`~/dev/magic_candle/re/overlays/`).

`ascii[n]` on such a string verifies, but prints as hex:

```
msg_00:
        .text   $d3, $ce, $c1, $cb, $c5, $d3, $a0, $c2, $c9, $d4, $c5, $a3, $af, $a1, $c0
```

Issue 0040 closed with "reverse video stays hex: `$80-$ff` has no built-in 64tass encoding", and 0094 added only `ascii` and `screencode`. That rule hits this case too, and the text can't be read.

Wanted: a type for such text that prints it as quoted text and still reassembles to the same bytes, e.g. `ascii7[n]` (or a modifier), emitted with a 64tass custom encoding (`.enc "high"` with `.cdef " _", $a0`) set up once at the top of the output.

Done when a snippet with a bit-7 string declared with the new type prints as quoted text and passes the round trip. README updated.

## Closing note

Rejected: not worth a text type and a custom encoding in the output (and `.cdef` support in mpu6502's assembler) for one program's bit-7 strings. Such text stays as hex bytes, as 0040 decided for `$80-$ff`; a comment on the line can give the text.
