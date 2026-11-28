---
title: An included virtual range over loaded memory silently drops the program's own code lines there
status: open
priority: high
labels: bug
---

The Magic Candle loads its engine under the KERNAL (`su2` at `$e000-$f3bb`, `su3` at `$f400-$ff7e`) and runs it with `$01 = $35`. Its `.flo` file includes `c64_kernal.flo` for the `banked` KERNAL entry points and has `code` lines on the jump tables at `$e000`, `$e003`, ... and `$f400`, ...

The output has no `*=$e000` at all: every line of the program in `$e000-$fffa` is gone, calls into it print as `lE096 = $e096` defines, and `--verify` counts the memory as virtual, so it reports neither a gap nor a difference:

```
Verify out/su0.asm: 13467 bytes emitted, 0 differ, 12546 virtual, 31 gaps
```

(none of the gaps is above `$cfff`). No warning either.

Cause: `c64_kernal.flo` line 1 is `$e000-$fffa virtual byte`. Included lines are weak (README: "any line of the including file that covers the same memory ... wins ... an included element it overlaps is dropped"), but here the included virtual range wins over the program's own `code` lines and the tracing stops at it. The same goes for `c64_basic.flo`'s `$a004-$c000` with code loaded under BASIC.

Workaround: a local `.flo` file with only the `banked` lines of `c64_kernal.flo`.

Done when:
- A program's own code (and data) lines inside an included virtual range win: the included range is dropped where it overlaps, as the README says, or at least split around them.
- The tracing goes into loaded memory under an included virtual range when the program's own lines say it's code, or: a warning when an included virtual range covers loaded memory, so the loss isn't silent.
- `--verify` doesn't count loaded memory as virtual just because an included range covers it.
- Snippet tests for code under the KERNAL and under BASIC.
