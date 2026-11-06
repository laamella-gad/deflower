---
title: Use a snapshot's bytes as background memory when disassembling an overlay
status: open
priority: medium
labels: enhancement
---

Multi-load games (the SSI Gold Box games have ~50 overlay files) keep a resident engine in memory and load overlays over part of it. An overlay calls into the engine, reads its tables and jumps through its vectors.

## What works today

Disassembling an overlay with an include of the resident labels:

```flo
deflower COMBAT.bin at $4000
include resident.flo     ; label, code and data lines only, no deflower line
$4000 code start
```

already gives:
- calls and data accesses into the engine print the resident names (`jsr engine_print`), without "memory the image doesn't load" warnings;
- included data lines on memory the overlay doesn't load print as `.virtual`, and only when used;
- `code` lines with parameters and `noreturn` apply at the overlay's call sites;
- the `.asm` holds only the overlay.

(Issue 0137 is about sharing such a label file with the resident engine's own `.flo` file.)

## What's missing: the resident bytes

The tracer only knows the overlay's bytes. Everything that depends on the value of resident memory fails:
- `jmp (vector)` through a resident vector isn't followed;
- address setups and lo/hi tables that live in resident memory can't be read;
- `--find`/`--dump` on the overlay can't see the engine.

Loading the overlay on top of a snapshot (`deflower game.vsf` + `load COMBAT.bin at $4000`) has the bytes, but the output is one `.asm` for all 64K, and the resident engine's code gets traced and printed again in every overlay's run.

## Proposal

A way to load background memory: bytes the tracer and the readers use, but which are no part of the output (like memory the image doesn't load today, only with values). E.g.:

```flo
deflower COMBAT.bin at $4000
background poolrad.vsf
include resident.flo
```

Questions to decide:
- The syntax: a `background` line, or an option on `load`.
- What the tracer does when a flow reaches background memory: stop there as it does on unloaded memory (most likely), or trace it without printing it.
- Verify: background bytes aren't emitted, so they don't count as gaps.
- Overlap with 0058 (a region in a separate `.asm` file): that one keeps one run and splits the output; this one keeps the runs apart.

Done when:
- An overlay run can read a snapshot's (or another file's) bytes as background without emitting them.
- `jmp (vector)` through a background vector is followed when the target is in the overlay, and named when it isn't.
- The `.asm` holds only the overlay's code and data, and verifies.
