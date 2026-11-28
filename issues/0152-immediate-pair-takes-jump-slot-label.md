---
title: An address built by an immediate lo/hi pair takes whatever label sits there, even a jump slot
status: open
priority: low
labels: enhancement
---

The Magic Candle save overlay p98 (`~/dev/magic_candle/re/overlays/p98.flo`) copies the engine's party data `$0800-$0cff` into its savegame buffer:

```
lda #$00
sta $30
lda #$08
sta $31
```

Deflower prints `lda #<jt_dead_9700` / `lda #>jt_dead_9700`, because the included `su0.flo` names `$0800` `jt_dead_9700` (the first jump table slot). Here the pointer is the start of a block copied as data, not that slot, so the reader sees a call target where the code means "the start of su0".

The overlay can't fix this for one operand: an own `$0800 su0_start` wins over the included name, but then every other use of `$0800` in the output gets it too.

Related: 0074 (detect address setup patterns), which made these pairs print as `#<`/`#>`.

Done when one of these exists:
- a way to name one operand, e.g. `$14f9 operand su0_start`;
- or a rule that an immediate lo/hi pair doesn't pick a label that only marks a `code` entry when the pair isn't used as a jump target (stored to a pointer that's read with `(zp),y`).
