---
title: README, CLAUDE.md and messages out of step with the code
status: done
labels: bug, cleanup
---

From a code review:
- README.md:416 says loaded memory nobody claimed prints as `.byte`; gaps print nothing, only a `*=` after them.
  The `.fill` wording leaves out `byte` ranges without a size (`Area.plain`) and that a comment also ends a run.
- CLAUDE.md doesn't mention `--dump <file.vsf> colour` (`look.dumpColourRam`); `printUsage` in `deflower.nim:8-15`
  lists neither `vic` nor `colour`.
- `c_writer.nim:68-69` explains the $4000 segment limit by "its size is a 16-bit word", but a 16-bit size holds
  $ffff; the reason is presumably oscar64's array size limit.
- `deflower test.prg from $c100` reports `doesn't hold from $c100 size $0`, a size the user never gave.
- `--find x.prg $10000` says "Not a byte ... an address is searched for on its own" instead of "not an address":
  `isAddress` only takes 3-4 hex digits.

Done when: each is fixed or the code changed to match.

## Closing note

- README: gaps aren't printed (a `*=` follows them); `.fill` runs are in placeholders and `byte` ranges without a size, up to a label, a comment or the range's end.
- CLAUDE.md names `look.dumpRegisters` and `look.dumpColourRam`; the usage lines list `--dump <file.vsf> vic|colour`.
- `segmentLimit`'s comment: well within a signed 16-bit int, as oscar64's is.
- `from` without `size` no longer reports a size: `doesn't hold from $c100`.
- `--find x.prg $10000`: `Not a byte or an address: $10000`.
