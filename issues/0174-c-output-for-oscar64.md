---
title: Write the disassembly as asm-like C for oscar64, next to or instead of the 64tass .asm
status: done
labels: enhancement
---

## Goal

A disassembly that verifies is the starting point of a port: the next step is C that does what the original did (the
c64-port-to-c workflow, oscar64 as the compiler). Translating by hand means thousands of instructions where a slip in
a carry or a flag goes unnoticed until play-testing. Deflower already knows everything a mechanical translation needs:
which bytes are code, where each routine starts, every label, every data area and its type, the comments. It could
write a `<binary>.c` with one C statement (or a few) per instruction, the `.flo` names and comments kept. The C reads
like the assembly and matches it exactly; turning it into idiomatic C is then done one routine at a time, against a
build that already works.

Example: Raid on Bungeling Bay (`~/dev/raidbb`), about 5,400 instructions in the game, 800 in the ending, 300 in the
high score overlay, all verified (0 differ, 0 gaps) and named.

## Proposed output

```c
// Moves sprites 4-7 (carrier and helicopter) one pixel right, with the x high bit.
void move_carrier_right(void) {
    ldy_imm(0x07);                                  // ldy #$07
_sprite:
    tya();                                          // tya
    asl_a();                                        // asl
    tax();                                          // tax
    inc_mem(vic_sprite_coords + x);                 // inc vic_sprite_coords, x
    if (!z) goto _next;                             // bne _next
    lda_mem(vic_sprite_x_high_bits);                // lda vic_sprite_x_high_bits
    eor_mem(sprite_msb_bits - 0x4 + y);             // eor sprite_msb_bits - $4, y
    sta_mem(vic_sprite_x_high_bits);                // sta vic_sprite_x_high_bits
_next:
    dey();                                          // dey
    cpy_imm(0x04);                                  // cpy #$04
    if (c) goto _sprite;                            // bcs _sprite
}                                                   // rts
```

From the ending of Raid on Bungeling Bay (`ending_out/ending01.asm`).

- **Registers and flags** are globals: `a`, `x`, `y`, `sp`, and `c`, `z`, `n`, `v` (`d`, `i` as needed). Each
  instruction is a macro or inline function from a small fixed header (`m6502.h`) that sets them as the 6502 does:
  `adc` with carry and overflow, `cmp`, `bit`, shifts and rotates through the carry. The header is hand-written and
  tested once; the generated file only calls it.
- **Memory** goes through one macro, `MEM(addr)`, so the same file builds on the C64 (oscar64:
  `*(volatile char *)(addr)`) and on a PC (`mem[addr]` in a 64K array). Data areas keep their addresses: an indexed
  read past the end of a table reads the next table, as it did on the 6502. Labels become `#define`d addresses
  (`#define lives 0x00b5`), arrays get their type (`word`, `addr`) only in comments; the bytes stay where they were.
- **Routines** (Deflower's routines: a code entry, or a `jsr` target, up to the next one) become C functions. `jsr` is
  a call, `rts` a `return`. Branches and `jmp`s inside the routine are `goto`s to its labels; `_local` labels map
  one to one. A `jmp` or a fall-through into another routine is a tail call (`other(); return;`).
- **Data** is written as initialised arrays at their addresses (oscar64: a `#pragma section`/`region` per area, as
  the c64-port-to-c skill places graphics; PC: one table of `{address, bytes}` copied into `mem[]` at start), or as
  `#embed` of the `export`ed files.
- **Comments**: the `.flo` comment above each routine and line goes above the C, the original instruction in a line
  comment after each statement.
- **I/O and KERNAL**: reads and writes to `$d000-$dfff` go through `MEM` too; a port hooks them. KERNAL calls (banked
  names) become calls to functions of the same name the port supplies (`chrout()`, `setnam()`).

## Decisions

- Decision: one C statement (or macro call) per instruction, no attempt at structured C (loops, if/else) in this
  issue. Readability comes from names, comments and dropping dead flag work (issue 0176), not from restructuring.
- Decision: the C must build with oscar64 and with a PC compiler (gcc/clang). Nothing oscar64-only in the generated
  bodies; the platform differences sit in `m6502.h`.

- Decision: `--c` on the command line (with `--watch`/`--verify` too) writes `<binary>.c` and `m6502.h` next to the
  `.asm`. No `.flo` syntax.
- Decision: no `--verify` for the C. The run prints `Writing game_out/game.c (N untranslated)`. Deflower's own tests
  check the rest: unit tests of `m6502.h` per instruction, and the snippet tests compile each generated `.c` with gcc.
  Comparing behaviour against the original waits for an emulator (issue 0096).
- Decision: no cycle counts in the first version.
- Decision: decimal mode always in `m6502.h`: `adc`/`sbc` check `d` at run time.
- Decision: interrupt entries are plain functions; `rti` restores the flags from the stack and returns. The port calls
  them.
- Decision: control flow of issue 0175 (indirect `jmp`, `rts` dispatch, stack tricks, entering another routine's
  middle, self-modified operands) is written as `UNTRANSLATED(0xaddr, "<instruction>")`, which stops at run time, and
  counted in the run's line. The output always builds.

## Related

- 0175: control flow that plain C can't express (indirect jumps, stack tricks, self-modified code).
- 0176: leave out flag computations nothing reads.
- 0096: running the code; an emulator could check the C against the original.
- 0173: following `$01`; the C needs the same knowledge to tell RAM from ROM at a call.

## Closing note

`--c` (with `--watch` and `--verify` too) writes `<binary>.c` next to each `.asm`, and `m6502.h`, and prints
`Writing <flo name>_out/<binary>.c (N untranslated)` (`c_writer`, `runner.writeCFiles`). Routines are functions,
labels inside them goto labels, other labels defines, the loaded memory that isn't virtual segments for `m6502_load`.
Banked names are functions the port writes, calls to unloaded memory `m6502_call`; neither pushes a return address.
The C snippets (`tests/snippets/c/`) compile their `.c` with gcc `-Wall -Wextra -Werror`; `tests/test_m6502.nim` runs
`tests/c/test_m6502.c` on `m6502.h`, under gcc and in oscar64's emulator. All the large snippets' programs give C
gcc builds without warnings; oscar64 builds most, but a whole snapshot (squirm, commando) doesn't fit next to the
compiled code, which is the port's to solve.

oscar64 (commit 9bac6de) drops `a` from `a + value + c` when `c` was just set from a bit, as by `lsr`; `m6502.h` put
the carry first in its sums until oscar64 fixed it (oscar64 issue 493), then went back to `a + value + c`.

Left for 0175: a self-modified operand could read its operand from `MEM` at run time instead of being untranslated.
