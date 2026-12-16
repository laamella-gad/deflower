---
title: A BIT skip's hidden entry and its bit can't both be code, and which one wins depends on the trace order
status: done
labels: bug
---

The BIT trick: a `$2c` (or `$24`) byte whose operand bytes are a 2- (or 1-) byte instruction entered from elsewhere.

The Magic Candle fast loader (`~/dev/magic_candle/re/engine/fl.flo`):
- `$c04c lda #$02 / $c04e bit $03a9`, entered at `$c04f` (`lda #$03`) by a `jmp` from `$c079`;
- `$c1dd sec / $c1de bit $18`, entered at `$c1df` (`clc`) by two `bne`;
- drive code `re/engine/drive/fl_drive.flo`: `$063c lda #$00 / $063e bit $80a9`, `$063f` called by a `jsr`.

Whichever of the two overlapping instructions is decoded first stays; the other is dropped (`warning: $c04e: the instruction runs into the instruction at $c04f, not decoded`) and its bytes become a gap. Which comes first depends on things unrelated to the spot: with only label lines on `$c04f` and `$c1df` both `bit`s decode (the hidden entries print as `label = $addr`); turning `$c1df` into a `code` line made both `$c04e` and `$c1de` fail. A `code` line on the `bit` itself doesn't help. In `fl_drive.flo`, `$063f` is reached early by its `jsr`, so `$063e` never decodes and had to be typed `.byte $2c`.

Done when: a flow into the middle of an instruction whose operand bytes decode to a complete instruction ending where the outer one ends keeps both, whatever the order: the outer instruction prints, the inner entry as `label = $addr` with its cross-references, and `code` lines on both addresses are accepted without a warning. Snippet tests for both trace orders.

## Closing note

`flow_analyser.hiddenInstruction` recognises a flow into a `bit`'s operand bytes that decode to an instruction ending where the `bit` ends; only a `bit`, as a flow into another instruction's operand is more often a mistake (`short/warnings.txt` keeps its `jsr load + 1` into an `lda #$60` warning); `traceHidden` follows its flow on (fall-through, and a branch's target) without an area of its own, recorded in `Subject.hiddenEntries`. When the hidden instruction is traced first, `runsIntoExistingArea` takes its area away and lets the outer instruction decode. No warning either way. The outer instruction prints, the hidden entry as `label = * + 1` above it (issue 0162) with its cross-references. Snippet `short/bit-skip.txt` covers both orders and a `bit $18` hiding a `clc`.
