---
title: Follow the value stored to $01 along each flow, to know what is banked in
status: open
priority: medium
labels: enhancement
---

The tracer doesn't know what is banked in at an instruction. The `.flo` file says it once for the whole run, through its includes: `c64_kernal.flo` hides the RAM under the KERNAL, `c64_kernal_names.flo` (issue 0157) only names the KERNAL's entry points. A program that switches, like The Magic Candle with its engine at `$e000-$ff7e` that runs with `$01 = $35` and banks the KERNAL in to call it, gets one view for all of its code: either every jump to `$e000` and up goes into the RAM, or none does, and a `banked` name wins for every `jsr`/`jmp` to its address whatever the program banked in.

Programs bank with constants: `lda #$35` / `sta $01`, sometimes `ldx`/`stx`, or a `lda $01` / `and #$fe` / `sta $01`. The tracer could carry the last value stored to `$01` along each flow, from a starting value (the snapshot's `$01`, `$37` for a `.prg`, or a `.flo` setting), and decide by it at each `jsr`, `jmp` and branch target whether the address is ROM or RAM:

- ROM: print the banked name, don't trace (what a `banked` line does now);
- RAM: trace it as code, even under an included ROM range.

## Open questions

- What to do where the value isn't known: after an `rts` to an unknown caller, at an interrupt entry, after a `jsr` to a routine that may change it, where two flows with different values meet. Probably fall back to the `.flo` file's view, perhaps with a warning.
- Whether the included ROM ranges (`$a004-$c000`, `$e000-$fffa virtual byte`) should then only apply where the value says the ROM is in, so loaded code under them is disassembled where the program runs it with the ROM out.
- How it relates to issue 0069 (one label per address) and to the I/O area (`$01` bit 2: the character ROM at `$d000`).
- Whether a `.flo` line should be able to state the value at a code entry, like `$e000 code engine` with `$01 = $35`.

An emulator that runs the code (issue 0096) would know the value for each instruction it runs, but only for the paths that run; this is the static version for the common case.
