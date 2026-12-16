---
title: C output: leave out flag computations nothing reads
status: done
labels: enhancement
---

## Goal

Generated C that sets `c`, `z`, `n` and `v` after every instruction (issue 0174) is correct but hard to read and slow
on a C64: oscar64 can't see that most of those flags are overwritten before anything reads them. Deflower has the
whole control flow of each routine, so it can find which flag values are read and write only those. The output
then shrinks toward what a person would write: `lda(x); sta(y);` becomes `y = x;`-like code with no flag work.

## Approach

- A liveness pass per routine, backwards over Deflower's flow: a flag is live after an instruction when a later
  branch, `adc`/`sbc`/`rol`/`ror`, `php` or other reader can see it before an instruction sets it again.
- Live across a routine's end: an `rts` hands flags to the caller (`jsr check; bcs ...` is common: the carry as the
  return value). Either assume everything is live at `rts` (safe, less gain), or work out per routine which flags its
  callers read after the `jsr` (the gain, needs all call sites to be known).
- Interrupt entries and `php`/`plp`: everything live.
- Each instruction macro gets a variant without flags (`lda_nf`), or the generator writes the plain C expression.

## Open questions

- Whether to also drop register writes nothing reads (`a` after a `lda` overwritten unused), or keep every register
  write so the C still matches the asm line for line.
- Whether to go further (folding `lda`/`sta` pairs into one assignment, `ldx #n` / `dex` / `bpl` into a `for`):
  probably a separate issue once this works.

## Related

- 0174: the C output.

## Closing note

Done: `findLiveFlags` computes the flags read after each instruction, over all routines (at a `jsr` the callee's
entry, at an `rts` what the callers read after their calls; a routine code we don't see may enter, an address-taken
one and a computed jump read everything). An instruction whose flags are all dead is plain C (`a = MEM(...)`,
`x++;`, `MEM(...) = a;`); a store always is. A `cmp`/`bit` with dead flags keeps only its read (`(void)MEM(...)`,
for I/O), an immediate one and a `clc`/`sec`/`clv` only the comment. `adc`, `sbc`, rotates, `pha`/`php` and the
illegal read-modify-write ops keep their macros; dead register writes stay. Snippet `c/flags.txt`.
