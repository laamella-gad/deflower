---
title: An address built by an immediate lo/hi pair takes whatever label sits there, even a jump slot
status: done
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

## Closing note

A new line, `<address> refers <label>`, names the operand of the one instruction at the address; every other use of the address keeps its name. The label is a `.flo` label or a banked name, printed plus or minus the distance, or else a name of its own for the operand's address, printed as a define at the top (`su0_start = $0800`). On an address setup's immediate it names both immediates (`lda #<su0_start` / `lda #>su0_start`), so p98 takes `$<first lda> refers su0_start`; a label there must be on the built address itself (issue 0034). `finders.resolveRefersNames` resolves the lines after `findAddressSetups`; a line on anything else or a name of its own given two addresses is an error.

It replaces the `selfmod` line (issue 0106), which named the operand of self-modifying code in the same way: a `refers` line there takes a label only, as what the image holds names nothing, and no longer warns when no traced code writes the operand. The `.flo` files in `tests/resources/` are converted (`selfmod` → `refers`); the snippets `invalid/selfmodtarget.txt` and `invalid/selfmodwithtype.txt` became `invalid/refers-modified-name.txt` and `invalid/referswithtype.txt`. A name of its own makes no cross-reference. The word was chosen over `operand`, which read as "the address is an operand". Snippets `short/refers.txt` and `short/invalid/refers-errors.txt`.
