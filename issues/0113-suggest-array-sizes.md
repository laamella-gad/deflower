---
title: Suggest array sizes from the loops that index them
status: done
labels: enhancement
---

Every array in `bigmac` was sized by reading the loops over it:
- `cpx #$28` after `sta $080c, x`: 40 bytes, one per screen column;
- `ldx #$00` ... `sta $097e, x` / `inx` / `cpx #$78`: 120 bytes cleared, twelve arrays of 10;
- `ldx #$04` ... `lda $c5fb, x` / `dex` / `bne`: 4 bytes at `$c5fc`.

The same instructions also tell where an array starts: the base of an indexed operand, less the lowest index (`$c5fb + 1`).

Want: deflower notices these patterns and offers the result, as a comment above the array's label or in the map, e.g. `; indexed by $3c60 with x 0-$77: 120 bytes` or a ready-to-paste `$097e byte[120]`:
- a loop that counts an index register up from a constant to a `cpx`/`cpy` constant, or down from a constant to 0 (`dex`/`bne`, `dey`/`bpl`), with an indexed access on that register inside it;
- the access's base and the counted range give the array.

Only as a suggestion, never as an area: a loop can cover several arrays at once, or part of one.

Done when: `bigmac` with no `.flo` lines for the arrays gets a correct size suggestion for `$080c`, `$097e` and `$c5fc`, and a short snippet covers the up and down loops.

## Closing note

In the map, as a suggestion: `memory_map.loopArrays` finds a backward `bne`/`bcc` after `inx`/`iny` and a
`cpx`/`cpy #n`, or a backward `bne`/`bpl` after `dex`/`dey`, with the register loaded with a constant at most four
instructions before the loop (nothing else writing it in between). Each absolute or zero-page access indexed with
that register inside the loop gives `base + first` to `base + last`: `$097e-$09f6 indexed by $3c60 with x $00-$77,
120 bytes`. A range inside one array already is left out, unless that is a skeleton's `untouched_`/`unused_` range
(bigmac's `$097e` sat in one). The map rather than a comment: the range often isn't labelled yet.

bigmac's test `.flo` without its lines for `$080c`, `$097e` and `$c5fc` gets `$080c-$0834` (40), `$097e-$09f6` (120)
and `$c5fc-$c600` (4). Snippet `short/loop-arrays.txt`.

