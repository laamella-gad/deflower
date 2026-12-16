---
title: A branch that an immediate load right before it decides still warns "falls through into data"
status: done
labels: enhancement
---

The Magic Candle world map overlay p01 (`~/dev/magic_candle/re/overlays/p01.flo`, at `$5000`):

```
$5eff lda #$00
$5f01 beq $5ee7
```

The flag is known from the load, so the `beq` is always taken and `$5f03` on is data (a flag byte `scan_only`, then tables). Deflower warns "$5f01: falls through into data at $5f03". The idiom (`lda #imm` with imm != 0 then `bne`, `lda #$00` then `beq`, also `ldx`/`ldy`) is used all over the game as a short `jmp`: p01 `$5c63`, p02 `$5c2e`, p95 `$84ed`-`$8503`.

Related: 0160 (an opposite branch pair ends the flow); here the flag comes from the immediate load right before the branch.

Done when a branch on Z or N directly after `lda`/`ldx`/`ldy #imm` that the value decides ends the flow like a `jmp` when it's taken (no fall-through trace, no warning), and has no target when it isn't. Snippet test with both cases.

## Closing note

Done together with 0160 in `flow_analyser` (`decidedBranch`). A `beq`/`bne`/`bmi`/`bpl` right after an `lda`/`ldx`/`ldy #imm` it falls through from is decided by the value: always taken, it ends the flow like a `jmp` (`Area.alwaysTaken`, so `endsFlow` and the blank line after it), with no fall-through trace and no warning; never taken, its target is labelled but not traced. The skipped flow is recorded (`Subject.decidedBranches`) and traced after all when another flow reaches the branch, when traced code writes the load's operand (`undecideSelfModified`, checked once the stack is empty, rerun until nothing changes: 2krace's self-modified `ldy #$ff` / `bmi`), or when a `selfmod` line names it. `cross_references` looks back past the untraced bytes after an always taken branch, so the code after them keeps its routine name. Snippet `short/decided-branch.txt`. Large snippets: zwark (`jsr sound_off` after `bne`/`beq`) and 3dgolf (`old_loader`'s `jsr`s after `lda #$20` / `bne`, a `jmp` after `bcs`/`bcc`) lose dead code, which shows as gaps.
