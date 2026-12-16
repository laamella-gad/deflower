---
title: C output: a routine split at a labelled address is named routine_XXXX, the label is dropped
status: done
labels: bug
---

## Goal

When the C writer starts a routine at an address the `.asm` doesn't treat as one (after `ldx #imm` `txs`, where a
jump from another routine lands, where a vector points: issues 0175, 0178), the function should get the `.flo`
label at that address. Now it gets `routine_XXXX`, and the label disappears from the `.asm` too.

## Findings

Raid on Bungeling Bay (`~/dev/raidbb`, `fragments/mod_7c00.flo`), `main_restart` is `ldx #$ff / sei / txs / cli /
jsr init_game`. The C splits after the `txs` (issue 0178) and calls `M6502_RESET_STACK(0x800d)`.

With a plain label line

```
$8009 code main_restart
$800d new_game
```

- `raidbb_out/raidbb.asm` prints no `new_game:` (nothing in the asm refers to `$800d`), and no comment above it.
- `raidbb_out/raidbb.c` has `void routine_800d(void)`, `routine_800d(); return;` and `case 0x800d: routine_800d();`.

With `$800d code new_game` both come out right (`new_game:` in the asm, `void new_game(void)` in the C), so that's
the workaround the raidbb `.flo` uses now. But the user can't tell from the `.asm` that `$800d` needs a name, or that
a plain label won't do.

## Proposal

- The C writer takes the label at a split address when the `.flo` has one, `code` line or not.
- The `.asm` keeps a label the `.flo` gives when the C writer splits there, or when `--c` is on keeps it always; or
  the run warns: `$800d: the C starts a routine here, name it with a code line`.

## Open questions

- Print such labels in the `.asm` too (a label nothing refers to, but the C uses), or only use them in the C.
- Warn about every `routine_XXXX` the C writes, so they get names like the rest.

## Related

- 0158: a `code` line's label dropped when nothing refers to it (done; this is the plain label case).
- 0175, 0178: where the C splits routines.

## Closing note

The C writer already took the label at a split; the label was gone before it ran. `$800d new_game` sits in
`fragments/mod_7c00.flo`, an included file, and `dropUnusedIncludes` dropped included labels nothing refers to,
on code too, unless they came from a `code` line. Now an included label on an instruction's first byte always
prints, with its comment, in the `.asm` and so in the C (one on an operand byte still goes when unused).
With `--c`, each `routine_XXXX` the C writes is a warning: `$800d: the C starts a routine here, routine_800d;
name it with a label`. `runner.run` writes the C before it prints the warnings. Snippets
`short/included-label-on-code.txt` and `c/split-label.txt`.
