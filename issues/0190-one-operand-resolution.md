---
title: One operand resolution and one reference iterator, shared by every output
status: open
priority: high
labels: cleanup
---

Architecture review, step 1 of 6 (0190-0195; do them in order).

What an operand refers to is decided in six places, each walking its own version of the same ladder (refers line,
self-modified, banked target, address setup, raw target, label at the address), and they differ:
- `subject.referencedAddresses` (`subject.nim:999`) skips refers names in `refersDefines`;
- `subject.warnUsedSkeletonRanges` (`:1079`);
- `cross_references.add` (`cross_references.nim:109`) returns early for an immediate refers;
- `result_writer.operandText` (`:388`) with `nameForImmediate`;
- `result_writer.localLabelErrors` (`:712-758`) skips virtual areas and handles `dtRta` banked targets;
- `c_writer.flowOf`, `refersName`, `immediate`, `memoryOperand` (`:195`, `:510-565`).
Only some check `bankedValueName`. `cross_references.labelAddress` (`:92`) and `result_writer.referredLabel`
(`:703`) have the same body. "What refers to this address" (instructions, `.addr`/`.rta` values, address setups)
is answered again in `verifier.gapFacts`, `c_writer.findCode`'s `pointers` and `referencedAddresses`.

Cost: every operand feature touches all of them (0152 touched five modules), and the outputs can disagree, e.g. a
cross-reference naming a label the .asm doesn't print.

Wanted:
- `resolveOperand(subject, area): OperandRef`, a variant: numeric (self-modified), refers(name, labelAddress),
  banked(name), setupLow/setupHigh(built), address(target, labelAddress), none. Computed once after the finders,
  or memoised.
- `iterator references(subject): (from, to, kind)` over instructions, `.addr`, `.rta` and address setups.
- The six places and `gapFacts` rewritten on top of them; the duplicate proc deleted.

Done when: no output decides an operand's meaning itself, and the snippet expectations are unchanged (or each
change is a bug the old disagreement caused, noted in the closing note).
