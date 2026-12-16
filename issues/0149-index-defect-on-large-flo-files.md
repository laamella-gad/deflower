---
title: A branch past $0000 or $ffff crashes with an IndexDefect
status: done
labels: bug, crash
---

Deflower crashes when the tracer decodes a branch whose target lies outside $0000-$ffff:

```
Error: unhandled exception: index -41 not in 0 .. 65535 [IndexDefect]
```

Reported on 5 of 51 Pool of Radiance overlay files with 300+ `code` lines. The number of entry points has nothing to do with it: the crash needs only one branch that leaves 64K. The `.flo` files loaded the overlays `at $0000`, which is likely the wrong address anyway, and put a backward branch near the start of memory.

## Reproduction

```
; a.bin: d0 d5 60  (bne -43 at $0000)
deflower a.bin at $0000
$0000 code start
```

gives `index -41`. `b.bin` = `d0 10 60` loaded `at $fffd` gives `index 65551`.

## Cause

`flow_analyser.relativeOperand` (`address + offset + 2`) doesn't wrap. `absoluteOperand` reads `address + 1` and `address + 2` without wrapping either, so an instruction at `$fffe`/`$ffff` probably fails the same way. Look for other `address + n` reads of `subject.memory` too: cross references, finders, the result writer.

## Open question: the output

On a real 6502 the program counter wraps, so the branch at `$0000` goes to `$ffd7`. Tracing can follow it with `and $ffff`. The output then has to reassemble, but mpu6502's assembler rejects the branch ("branch target is -65577 bytes away, out of range"), and 64tass probably does too. The options are:
- don't follow a wrapping branch: warn, and print the instruction as `.byte`s with the instruction in a comment, like an opcode that doesn't reassemble;
- follow it, wrap the address, and print it as `.byte`s;
- teach mpu6502 to wrap branches, if 64tass does.

Decide before fixing.

Done when:
- No address arithmetic on memory goes outside $0000-$ffff.
- A branch or operand that crosses $0000/$ffff gives a warning (or is followed, per the decision), not a crash, and the output reassembles.
- Short snippets for a branch back from `$0000`, a branch forward past `$ffff`, and an instruction whose operand bytes run past `$ffff`.

## Closing note

A branch target and the address after an instruction now wrap around $ffff, as the 6502's program counter does: mpu6502's `branchTarget`, used by the tracer, `target` and the output. The output prints a wrapped branch as a normal one (`bne lFFFC` at $0000), and mpu6502's assembler wraps the branch distance as 64tass does (`branchDistance`), so it reassembles. `wordAt` reads its high byte from $0000 for $ffff, and `jmp ($ffff)` no longer marks a pointer that would run past $ffff. An instruction whose operand would run past $ffff was already refused with "the instruction runs past the image, not decoded". Snippet `short/branchwrap.txt`.
