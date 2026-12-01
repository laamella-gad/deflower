---
title: One origin field and one precedence rule for own and included lines
status: open
priority: medium
labels: cleanup
---

Architecture review, step 5 of 6 (after 0190-0193, which shrink the places that read the flag).

"Included lines are weak" is enforced by application order (`runner.nim:39` sorts by `(not banked, included)`),
then open-coded in `annotate` (`subject.nim:712-860`: `weakLosesLabel`, `replacesLabel`, `nameless`,
`overlapsOwnArea`, `insideOwnArea`, `unnameIncludedArrays`, `keepNameless`, `commentIncluded`), then fixed up by
`checkBankedCodeEntries` (`:868`) and `dropUnusedIncludes` (`:1031`), and checked again in analysis
(flow_analyser `:289` for 0151 and `:291` for 0141, `labelDataReference` `:558`, `findZeroPagePointers`,
`warnUsedSkeletonRanges`, `isSkeletonRange`). The flag sits on five types (`Annotation`, `Label`, `Area`,
`CodeEntry`, `MemoryLocation.commentIncluded`), each read with its own rule; subject.nim mentions "included" 71
times.

Wanted: an `origin` (own, or included with its order) on labels, comments, areas and banked names, decided by one
`wins(new, old)`; own-versus-included overlap settled on the `Annotation`s before memory is touched where the sizes
allow (only `until`/`lengthbyte` need the bytes). `dropUnusedIncludes` stays as the use-based finalise step.

Done when: precedence is decided in one place, analysis passes don't test `included`, and the snippets are
unchanged.
