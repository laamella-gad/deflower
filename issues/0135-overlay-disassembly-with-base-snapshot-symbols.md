---
title: Disassemble overlays using a snapshot memory image as environment
status: open
priority: high
labels: enhancement
---

In complex C64 multi-load games (such as the SSI Gold Box series, which features 51 separate overlay files), overlays cannot be disassembled cleanly in complete isolation.

When an overlay (e.g. `COMBAT.bin`, `DUNGEON.bin`, `MDRIVER.bin`) runs:
1. It relies on the resident game engine located in memory below `$3BEA` and above `$BA00`.
2. It calls resident helper subroutines via `JSR` and jumps through resident vectors.
3. It accesses initialized Zero Page variables and hardware registers.

Today, disassembling an overlay file requires either:
- Running Deflower on the overlay binary alone: this produces hundreds of `warning: jsr $xxxx goes into memory the image doesn't load`, leaves targets as raw uninformative numbers (`l3CC3`), and cannot trace flow returning from or dispatched through resident routines.
- Or loading the overlay on top of a `.vsf` snapshot via `load overlay.bin at $xxxx`: this replaces memory, but `runner.write` generates a single monolithic `.asm` file for the entire 64K snapshot rather than an isolated, modular assembly file for the overlay.

## Proposal

Allow an overlay disassembly run to inherit an execution environment from a base image (such as a `.vsf` snapshot or resident `.flo`), where:
- The base image provides memory bytes, labels, and data declarations as background context.
- External calls from the overlay into the base image resolve to the base image's declared labels (`game_loop`, `irq_handler`, `file_loader`, etc.) rather than emitting warnings or `lXXXX` placeholders.
- The output assembly (`out/<overlay>.asm`) only emits code and data belonging to the overlay itself (plus `.include "resident.flo"` or label definitions), rather than dumping all 64 KB of the base snapshot.

## Syntax ideas

```flo
deflower COMBAT.bin at $4000 in poolrad.vsf
```
or:
```flo
deflower COMBAT.bin at $4000
environment poolrad.flo
```

Done when:
- An overlay binary can be disassembled against a snapshot environment.
- External JSRs and data accesses in the overlay resolve to labels defined in the environment.
- The emitted assembly file contains only the overlay's code and data.
