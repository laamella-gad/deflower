---
title: Report how much of a disassembly is code, typed data and plain bytes
status: done
labels: enhancement
---

`bigmac` from scratch verified with 0 differ and 0 gaps, the "done" of `CLAUDE.md`. Most of the 41371 bytes emitted are plain `byte` lines that only close the gaps: the level data, the music data, the copies at `$7000`, the loader leftovers. "0 gaps" doesn't tell that apart from a disassembly where every table is understood.

Want: the verify report, or the map, gives a breakdown:

```
Verify out/bigmac.asm: 41371 bytes emitted, 0 differ, 24165 virtual, 0 gaps
  code 9870, text 412, typed data 6240, plain byte 24849, auto labels 312
```

- **Code**: bytes in decoded instructions.
- **Text**: `screencode`/`ascii` areas.
- **Typed data**: arrays of a declared type and size other than a bare `byte` range: `byte[40]`, `word`, `addr`, ...
- **Plain byte**: `byte` ranges with no size, and `UNKNOWN` placeholders.
- **Auto labels**: what [0090](0090-report-auto-labels.md) asks for.

Plain byte ranges that something references are the ones to look at next; the map could list them in order of size, or of references.

Done when: `--verify` prints the breakdown, covered by the snippets' verify lines, and `CLAUDE.md` explains it.

## Closing note

The verify report's second line: `  code 9665, text 263, typed data 9220, plain bytes 22225, auto labels 510`
(`verifier.breakdown`). It counts the loaded bytes that aren't virtual by what covers them, so the four add up to
the bytes emitted (checked over all snippets). Plain bytes are untyped ranges and `byte` ranges without a size
(`Area.plain`, from the new `Annotation.sized`); a sized `byte[40]` or a single `byte` is typed. Auto labels count
every `lXXXX`/`dXXXX`/`aXXXX` left after the analysis. Listing the plain ranges by size or references is left out:
the map already lists them with their ranges.

