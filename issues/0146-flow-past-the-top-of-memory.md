---
title: Flow past $ffff wraps to the bottom of memory
status: open
priority: low
labels: bug
---

On a 6502 the program counter wraps: a `bne` at `$ffee` to `$10010` lands at `$0010`, and an instruction at `$fffe`
takes its operand from `$ffff` and `$0000`. Deflower warns `the branch goes out of memory, not decoded` and leaves
the branch out, so the output has a gap there.

When a run has 64K of memory, wrap: decode the instruction, trace on at the wrapped address and print it so that it
reassembles (check what 64tass makes of a branch across the top). With memory in segments (C128 banks, cartridges),
work out first what flow past the end of a segment means.

Done when the wrap case is traced and verifies, with a snippet, and the segmented case is decided.
