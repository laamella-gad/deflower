---
title: C output: indirect jumps, stack tricks and self-modified code
status: done
labels: enhancement
---

## Goal

The C output (issue 0158) maps `jsr`/`rts` to calls and returns and branches to `goto`. Some 6502 control flow
doesn't fit that. Each case needs a translation, or a clear error that names the address and says which `.flo` line
would fix it, so the generated C never silently does something else than the original.

## Cases

- **Indirect `jmp ($xxxx)`.** C can't jump to a computed address. Translate to a `switch` on the vector's value over
  the targets Deflower knows (the `addr` entries that are stored to the vector, the `.flo`'s code lines in the
  vector's table), with a `default:` that stops with the address. Raid on Bungeling Bay has three:
  `jmp (object_window_test_vector)`, `jmp (x_step_vector)`, `jmp (y_step_vector)`. A `.flo` line could list the
  targets where the stores aren't constants.
- **`rts` dispatch** (`pha`/`pha`/`rts` with a table of `rta` values): the same `switch`, keyed on the two bytes
  pushed. Deflower already traces `rta` tables (`addReturnAddress`).
- **Stack tricks.** `pla`/`pla`/`rts` (return to the caller's caller, as in the raidbb loader's `get_bit`), `tsx` and
  writes into the stack page, `jsr` to a routine that never returns, `rts` into a different routine. With a C call
  stack these break. Options: a C stack of return points kept beside the 6502 stack (`jsr` pushes, `rts` pops and
  checks), with a `longjmp`-style unwind for `pla pla rts`; or report them and let the user rewrite that routine by
  hand. Code that only uses `pha`/`pla` for data is fine: `sp` and `MEM(0x100 + sp)` work as on the 6502.
- **Self-modified operands.** A `refers` line already names them. The C reads the operand from memory at run time:
  `lda #imm` whose immediate is written becomes `lda(MEM(0x6e5d))`, `lda abs` with a written address becomes
  `lda(MEM(MEM(op) | MEM(op + 1) << 8))`. Code that writes whole instructions (opcodes, not only operands) can't be
  translated: report it. raidbb's scroller (`scroll_view_*_1px`) modifies operands only.
- **Code copied and run elsewhere** (overlays, code under I/O, movers): the C is written at the run address, so it
  comes from a run of its own (`deflower <bin> at <run address>`), as the `.asm` does now.
- **Branch into the middle of an instruction / BIT skips** (issue 0145): a hidden instruction is a separate entry with
  a label of its own in C; the outer `bit` stays one statement. Works with `goto` as long as both are in one routine.
- **A branch or `jmp` into another routine's middle**: a tail call can only enter at a function start. Split the
  target routine at that label (a second function that the first falls into by calling it), or reject with the address.

## Open questions

- Shadow return stack or reject: which stack tricks are common enough to translate.
- Whether a `.flo` keyword should mark a routine as "port by hand" so the C writes a stub with the original
  instructions in a comment.

## Related

- 0158: the C output this extends.
- 0145: BIT skips.
- 0011: indirect jmp followed as absolute.

## Closing note

Done in `c_writer`, with the snippets `c/computed.txt`, `c/unwind.txt` and `c/untranslated.txt`:
- A jump to a computed address goes through `<binary>_goto(address)`, a switch over all routine starts that calls
  `m6502_untranslated` for any other address: `jmp (pointer)` through `m6502_vector` (the `$xxff` page wrap), an
  `rts` at a stack depth of 2 or more (an address the routine pushed) through `m6502_pull_address() + 1`, and a
  `jmp`/`jsr` whose operand the code writes through `m6502_word_at`.
- Other written operands are read when the instruction runs: `MEM(0xA+1)` for an immediate or a zero page address,
  `m6502_word_at(0xA+1)` for an absolute one. Only an instruction whose opcode the code writes stays untranslated.
- A routine also starts where a jump from another routine or any `jsr` lands (`layout` splits until none lands in a
  middle), where data, an address setup or a loaded vector points, and after `ldx #imm` `txs`. A BIT skip's hidden
  instruction is a goto label.
- `findStackUse` follows the depth through each routine: an `rts` below the entry depth returns past its caller,
  and calls to such a routine (and to its callers, as far as it unwinds) save `sp` and return when it isn't back.
- Over the large snippets, untranslated statements went from 255 to 76; most of the rest are `jsr`s into a KERNAL
  jump table the `.flo` file marks as data, and code a trainer patches.
