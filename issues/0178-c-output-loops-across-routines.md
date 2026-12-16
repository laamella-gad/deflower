---
title: C output: loops that jmp between routines grow the C stack
status: done
labels: enhancement
---

## Goal

The C output (issue 0174) writes a `jmp` or a fall-through into another routine as a tail call, `other(); return;`.
When that never returns, as a 6502 main loop doesn't, each pass adds a C stack frame. On a PC that takes long to
matter; with oscar64 on a C64 the stack overflows soon. The C must run as long as the original does.

## Findings

Raid on Bungeling Bay (`~/dev/raidbb`, `raidbb_out/raidbb.c`):

```c
void main_restart(void) {   ... txs(); ... jsr(0x8010); init_game(); next_life(); return; }
void next_life(void) {      jsr(0x8013); init_life(); jsr(0x8016); play_life(); after_life(); return; }  // jmp after_life
void after_life(void) {     ... if (!z) { next_life(); return; } ... restart_after_end(); return; }
void restart_after_end(void) { jsr(0x804d); check_hiscore(); main_restart(); return; }  // jmp main_restart
```

- `next_life` → `after_life` → `next_life`: one frame pair per life.
- `restart_after_end` → `main_restart`: one chain per game.
- `game_frame` (called with `jsr` from `play_life`) does `beq main_restart` for the restart key. On the 6502,
  `main_restart` resets the stack with `ldx #$ff / txs`; in C the frames of `play_life` and `game_frame` stay under
  it forever.

None of these return, so nothing is wrong yet, but the depth only grows. 241 tail calls in that file.

## Proposal

- Routines only ever entered by `jmp`, a branch or a fall-through (never a `jsr`, not an interrupt or `code` entry
  the port calls) don't need a C function: write them inside the routine that jumps to them, as `goto` labels. When
  several routines jump into the same one, merge them into one function: the group of routines connected by
  `jmp`s and branches, entered by `jsr`, becomes one function with one label per routine. In the example
  `next_life`, `after_life`, `restart_after_end` and `game_won` (reached only by `jmp` and branches) would join
  `main_restart`'s function.
- A `txs` that sets the stack to a constant (`ldx #$ff / txs`) means "forget all callers". The C can do the same with
  a `setjmp` at the start (in `main` or where the port starts the program) and a `longjmp` there when a routine
  jumps to a `txs` routine from below. Or the port runs the program as `for (;;) main_restart();` and the generated
  code `return`s up the whole chain instead (needs every caller to return at once after the call: a flag).
- Keep the tail call where the target is also entered by `jsr` and the jump really is a tail call (the target's
  `rts` returns to our caller): that one doesn't grow the stack beyond one frame, as the call returns.

## Open questions

- Merge groups, or `goto` into a copy of the target (code size).
- `setjmp`/`longjmp` for `txs` resets: oscar64 support, and whether it's worth it or the merged function plus a
  top-level loop covers the usual case (main loop and restart).
- What to do when a merged group gets large (a whole game in one function): fine for gcc, maybe not for oscar64.

## Related

- 0174: the C output.
- 0175: stack tricks (`pla pla rts`), which also break the one-function-per-routine model.
- 0177: hooks on backward branches; a merged group's back jumps get them too.

## Closing note

Done in part, the rest left open until a real program needs it:
- oscar64 (`-O1` and up) and gcc `-O2` turn `f(); return;` into a jump, so tail calls between routines, the
  `next_life` → `after_life` → `next_life` loop too, don't grow the C stack. README says so; at gcc `-O0` they do.
- The instruction after `ldx #imm` `txs` (instructions that leave `x` alone, like raidbb's `sei`, may sit between them) starts a routine, and the `txs` runs `M6502_RESET_STACK(address)` with it:
  a port can `longjmp` to its top level there and call `<binary>_goto(address)`. Meant to cover `game_frame`'s
  `beq main_restart` from under `play_life`, but doesn't yet in raidbb: see Reopened. `setjmp`/`longjmp` work under oscar64 at `-O1`; at `-O2` a test hung,
  so the hook leaves the choice to the port.
- Merging routines only entered by jumps into one function isn't done.

## Reopened

raidbb's `main_restart` ($8009) is `ldx #$ff / sei / txs / cli`. The stack reset check (`c_writer.nim`, the
`Opcode.TXS` loop) only takes an `ldx #imm` exactly 2 bytes before the `txs`, so the `sei` hides it: no
`M6502_RESET_STACK` in `raidbb_out/raidbb.c`. `game_frame` (`beq main_restart`, $8030), `quit_game` ($80dd) and
`attract_mode` ($8388) jump to `main_restart` from inside routines entered by `jsr`, and each restart leaves their C
frames on the stack.

- Fix: walk back from the `txs` over instructions that don't write `x` (`sei`, `cli`, `cld`, `clc`, `sec`, `nop`,
  stores, `lda`/`ldy`, ...) to an `ldx #imm`, inside the same straight-line block (no label between, so no other
  path reaches the `txs` with a different `x`).
- Snippet case: `ldx #$ff / sei / txs`.

## Closing note (reopened part)

Fixed by issue 0207: `loadsX` asks `subject.immediateLoadBefore`, which walks back over instructions that leave `x`
alone, past a branch it falls through, and stops at a label, so `ldx #$ff / sei / txs` resets the stack with
`M6502_RESET_STACK` and the instruction after the `txs` starts a routine. Snippet: `c/reset-stack-sei.txt`. Merging
routines only entered by jumps stays undone, as above.
