---
title: jmp ($xxff) reads its high byte from $xx00, as on the 6502
status: done
labels: bug
---

The NMOS 6502 doesn't carry into the high byte of the pointer for `jmp (indirect)`: `jmp ($c0ff)` reads the low byte of the destination from $c0ff and the high byte from $c000, not $c100. Programs rarely rely on it, but some do, and some copy protections use it.

Deflower reads the pointer as a plain word (`src/deflower/flow_analyser.nim`, the `Opcode.JMP` case with `AddressingMode.Indirect`):

- it follows `subject.wordAt(addrLocation)`, the high byte from $c100, so it traces the wrong destination;
- it registers an `addr` data area of two bytes at $c0ff, covering $c0ff-$c100, while the bytes the jump uses are $c0ff and $c000;
- for `jmp ($ffff)` it registers no area at all (issue 0149 left that out to avoid running past $ffff), though the pointer is $ffff and $ff00.

## Repro

```
*=$c000
        .byte $c2               ; high byte the 6502 uses
*=$c0ff
        .byte $00               ; low byte
        .byte $c3               ; high byte Deflower uses
*=$c200
        jmp ($c0ff)             ; code entry: the 6502 goes to $c200
```

Deflower traces to $c300 instead of $c200.

## Open questions

- How to show the pointer: the two bytes aren't next to each other, so one `addr` area can't hold them. Perhaps a `byte` area at each, labelled, with a comment on the `jmp` naming both; or no area and only a warning.
- Whether to warn: a `jmp ($xxff)` is either the bug used on purpose or a program error; a warning naming the address it really goes to would help either way.
- The 65C02 fixed this; Deflower only does the NMOS 6502, so follow the NMOS behaviour.

## Done when

The tracer follows the destination the 6502 jumps to for `jmp ($xxff)`, the pointer bytes are marked as decided above, and a short snippet covers `jmp ($c0ff)` and `jmp ($ffff)`.

## Closing note

The tracer reads the high byte of a `jmp (indirect)` pointer from `pointerHighByte` (subject.nim): the next address in the same page. For a pointer at $xxff it follows the destination the 6502 jumps to, marks both pointer bytes as `.byte` areas where they are still free, labels the high byte, and warns: `jmp ($c0ff) reads its high byte from $c000, not $c100, as the 6502 does`. `cross_references` prints `; high byte of the pointer at aC0FF` above the high byte's label. `jmp ($ffff)` reads $ffff and $ff00. Snippet `short/jmpindirectpage.txt`.
