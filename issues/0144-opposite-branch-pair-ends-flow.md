---
title: Two branches on the same flag with opposite conditions are treated as falling through
status: done
labels: enhancement
---

The Magic Candle `su0` (`~/dev/magic_candle/re/engine/su0.flo`): `$0e87 cmp #$30 / bne $0e7b / beq $0e6a`. The second branch is always taken, so `$0e8d` on is data (the digraph tables). Without a data line there, Deflower decoded the bytes as `jsr $4554` and a jam; with one it warns "falls through into data at $0e8d".

Done when: two conditional branches in a row that test the same flag with opposite conditions (`bne`/`beq`, `bcc`/`bcs`, `bpl`/`bmi`, `bvc`/`bvs`, either order) end the flow like a `jmp`: no fall-through trace and no warning. Snippet test.

## Closing note

Done with 0155, which has the details: the second of two branches in a row on the same flag with opposite conditions, reached by falling through the first, is always taken and ends the flow like a `jmp`. Snippet `short/decided-branch.txt`; zwark's `bne`/`beq` before `jsr sound_off` is one.
