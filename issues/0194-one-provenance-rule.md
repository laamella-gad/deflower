---
title: One origin field and one precedence rule for own and included lines
status: done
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

## Closing note

`subject.Origin` says where a line comes from: own (the default, also for everything Deflower makes up) or included,
numbered by the line's index in its run (`includedOrigin`, set by `flo_reader`). `Origin.wins(new, old)` is the one
precedence rule: an own line wins over any, an included one only over an earlier included one. `Annotation`,
`Label` (so banked names too), data `Area`s, `CodeEntry` and `MemoryLocation.commentOrigin` carry an origin instead of
the five `included` flags.

`annotator` applies the rule through `wins` on labels, areas and comments: `losesTo` (was `overlapsOwnArea`, now for
the whole line and each element), `losesInside` (was `insideOwnArea`), `givesWay` (an included name repeating the
other name at its address, label against banked name, both ways), `unnameIncludedArrays` (an included array the new
line wins over). `weakLosesLabel`/`replacesLabel` collapsed into `losesName`. `checkBankedCodeEntries` became
`settleAnnotations`, which also warns about an own code line in an included virtual area (0141). An included code line
that loses to an own data line (0151) gets no code entry, so the flow analyser no longer reads provenance at all.

Stopped short of settling the overlap on the `Annotation`s before memory is touched: the own lines are applied first,
so when an included line arrives memory holds exactly the own areas, and an interval list of them would duplicate
`registerArea`'s coverage and `dataEnd` for no gain. The runner's sort (banked first, then own before included) stays.
Banked names follow `wins` too: of two included banked names at one address the later one stays (before, the first
did; no built-in include has two). Snippet: `short/banked-included-later.txt`.

Provenance reads left after configuration, each one named query: `Area.isIncludedData` (no auto label in an included
area, `labelDataReference`; the use-based `dropUnusedIncludes`), `Area.isOwnData` (a zero-page pointer the user's own
line types isn't one, `findZeroPagePointers`), `isSkeletonRange` (only the user's own `untouched_`/`unused_` ranges
warn) and `origin.isOwn` on a label or banked name in `warnUsedSkeletonRanges` (an included label names what is
really there), `dropUnusedIncludes` and `isPrintedBanked` (included names print only when used).
