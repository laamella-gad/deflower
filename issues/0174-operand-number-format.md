---
title: Choose how an operand's number prints: decimal, binary or a character
status: open
priority: low
labels: enhancement
---

Every number operand prints as hex: `lda #$28`, `and #$7f`, `cmp #$41`. Often another base says more: `ldx #40` (a
screen row), `and #%01111111` (a mask), `cmp #'a'` (a key). SourceGen
([0061](0061-investigate-6502bench-features.md)) lets each operand pick hex, decimal, binary, character or a symbol, with the
symbol's low or high part.

Deflower already names operands with `refers` ([0146](0146-selfmod-immediate-operand.md)); this is the other half,
the number's form when no name fits.

To decide:
- Syntax: a word on a `refers`-like line (`$c012 operand decimal`), or `refers` taking a format too.
- Whether a character prints with the current `.enc`, and which immediates may print as one (screen code or PETSCII).
- Whether a data line's type gets the same choice (`byte[8] binary` for a sprite row).

Done when: a `.flo` line picks an operand's number format, the output reassembles, and a short snippet shows each format.
