---
title: One operand resolution and one reference iterator, shared by every output
status: done
labels: cleanup
---

Architecture review, step 1 of 6 (0206-0211; do them in order).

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

Cost: every operand feature touches all of them (0168 touched five modules), and the outputs can disagree, e.g. a
cross-reference naming a label the .asm doesn't print.

Wanted:
- `resolveOperand(subject, area): OperandRef`, a variant: numeric (self-modified), refers(name, labelAddress),
  banked(name), setupLow/setupHigh(built), address(target, labelAddress), none. Computed once after the finders,
  or memoised.
- `iterator references(subject): (from, to, kind)` over instructions, `.addr`, `.rta` and address setups.
- The six places and `gapFacts` rewritten on top of them; the duplicate proc deleted.

Done when: no output decides an operand's meaning itself, and the snippet expectations are unchanged (or each
change is a bug the old disagreement caused, noted in the closing note).

## Closing note

New module `src/deflower/operands.nim` (imports only `printing` and `subject`):
- `resolveOperand(subject, area): OperandRef`, an object variant over `OperandKind` (`okNone`, `okNumeric`,
  `okRefers` with `own`, `okBanked`, `okSetup`, `okAddress`) with `target`, `labelAddress`, `name` and `half`
  (`SetupHalf`, the low or high byte of a setup's immediate, also under a refers line). It takes instructions and
  `.addr`/`.rta` elements. Order: refers line, self-modified, banked flow target, address setup, address. It is
  worked out on each call, not memoised: labels change after the finders (auto labels dropped by
  `findSelfModifications`, included ones by `dropUnusedIncludes`), and it is cheap.
- `iterator references(subject): Reference` (`at`, `target`, `source`: `rsInstruction`, `rsAddr`, `rsRta`,
  `rsSetup`) yields the raw facts: instruction operands, `.addr`/`.rta` values (virtual ones too), then the built
  addresses, in the order `gapFacts` lists them.
- `labelAddress(subject, address)` replaces the duplicates `cross_references.labelAddress` and
  `result_writer.referredLabel`.
- `referencedAddresses`, `dropUnusedIncludes` and `warnUsedSkeletonRanges` moved here from `subject`, with
  `exactLabel` and `bankedValueName` (now private).

Rewritten on top of them: `cross_references.add`, `result_writer.operandText` (`nameForFlow` and
`nameForImmediate` gone, `namedOperand` takes the `OperandRef`), `result_writer.printData`'s `.addr`/`.rta`,
`result_writer.localLabelErrors` (`referredLabel` gone), `c_writer.refersName`/`immediate`/`memoryOperand` and
`findCode`'s pointers, `verifier.gapFacts`, and the three moved procs. The differences kept as explicit choices at
the call site: the cross-references skip a refers line with a name of its own or on an immediate;
`localLabelErrors` skips virtual areas; `referencedAddresses` and the C pointers skip virtual `.addr`/`.rta`,
`gapFacts` doesn't; the C reads a self-modified operand at run time before looking at a refers line.

Left alone: `c_writer.flowOf` and `transfer` still ask `subject.bankedTarget`: they route the flow (a jsr to a
banked address calls the banked routine whatever name a refers line gives the operand), as the tracing does,
rather than name the operand. `memory_map.loopArrays` and the verifier's numeric instruction text read the raw
target on purpose.

Two edge cases now follow the .asm, with no snippet affected: the address an address setup builds no longer
keeps an included label or banked define alive when the setup's immediate is self-modified (the .asm prints it
as a number), and the setup's address counts as referenced only when it has a label of its own. The snippet
expectations are unchanged.

