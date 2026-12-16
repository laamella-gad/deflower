---
title: A code entry in leftover code traces into graphics without a warning
status: done
labels: enhancement
---

While filling `bigmac`'s gaps, the code at `$c7fb` looked like part of the music player and got a `code` line. It is the remains of a loader, and its first instruction is `jsr $3013`, into the middle of the sprites at `$2b00-$3880`. Deflower decoded the sprite bytes there as code (`beq`, `nop @w $00ff`, `slo ($fb, x)`, `brk`), without a warning, because no area covered them yet. The only hint was two new gaps in the middle of the sprite block in the verify report.

A trace from an entry the user added by guess is weaker than one from a vector or the snapshot PC, and it can reach memory that plainly isn't code:
- it decodes a `brk` or an illegal opcode within a few instructions;
- the bytes look like graphics: mostly `$00`, with patterns repeating at a 3-byte stride (sprites) or within 8-byte cells (characters), or they lie inside the charset or sprite range the snapshot's VIC registers point at, which `--init` already knows.

Want: a warning when a trace reaches such memory, naming the entry it came from, e.g. `warning: $3013: jsr from $c7fb into what looks like sprite data`. The illegal-opcode and `brk` cases already have most of what is needed (`Warning`); the VIC ranges would need `--init`'s facts at analysis time, or a `.flo` line for them.

Related: [0081](0081-flag-unreferenced-code-and-leftovers.md) points out leftovers in gaps; this is the other side, a trace that wanders into data because of one.

Done when: `bigmac` with `$c7fb code` warns about the flow into the sprites at `$3013`.

## Closing note

`flow_analyser.countSteps` counts, for each decoded instruction, the instructions since its flow's last `jsr`, `jmp`,
`rta` or code line (`Subject.flowSteps`), and the illegal opcodes among them. A `brk`, or a second illegal opcode,
within 8 instructions warns once per start, at the `jsr`/`jmp`/`rta` or the code line:
`warning: $c7fb: jsr $3013 (l3013) reaches a second illegal opcode, slo, at $3018 after 2 instructions: data?`
(bigmac with `$c7fb code` and the sprites untyped). One illegal opcode alone doesn't warn: 2krace's `clear_screen`
starts with a real `lax #$00`. Over the real programs no new warning appears; the synthetic `duplicateopcodes` and
C `untranslated` snippets, made of illegal opcodes and a `brk`, now get one each. The graphics look of the bytes and
the VIC's charset and sprite ranges aren't used: the decoded `brk`s and illegal opcodes were enough here.
New snippet `short/suspect-flow.txt`.

