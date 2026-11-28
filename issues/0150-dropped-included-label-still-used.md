---
title: The label of a dropped included element is still printed in operands, so the output doesn't reassemble
status: done
labels: bug
---

When an included line is dropped because another line covers its memory (README: included lines are weak), operands still refer to it by its label, but the output never defines that label. `--verify` then fails at the reassembly. Two cases from The Magic Candle (`~/dev/magic_candle/re/overlays/`):

**Two included files name the same virtual address.** `p15.flo` had `include engine_labels.flo`, whose `glo.flo` names `$4110 virtual byte[10] group_4110`, followed by `include pbig_layout.flo` with only

```
$4110 virtual byte[10] walkable_tiles
```

Operands print as `walkable_tiles` (6 uses), but there is no `.virtual` block or define for either name:

```
Verify out/p15.asm: doesn't reassemble: line 502: walkable_tiles is not defined
```

Probably one included element drops the other, and the unused-include pruning (`dropUnusedIncludes`) then removes the element whose name the operands print.

**An own line covers only part of an included array.** `combat_layout.flo` has `$ca20 virtual byte[8] neighbour_x`. `p06.flo` declared its own `$ca20 virtual byte[4]` (the overlay name buffer). The own line wins and the included array is dropped, but `$ca24` (outside the own 4 bytes, inside the dropped 8) still prints as `sta neighbour_x + $4`:

```
line 415: neighbour_x is not defined
```

Also: an included label at an exact address inside the own array (`$ca28 neighbour_y`) is printed instead of the own array's `+8` offset name.

Workarounds: put the override in the top-level `.flo` (an own line over an included one of the same size replaces it cleanly), or make the own array cover the whole included range.

Done when:
- An operand never refers to a label that the output doesn't define. When an included element is dropped, its label goes with it, and addresses it covered (outside the winning line) print as a plain address or a define, or the uncovered part of the included element is kept.
- Two included lines on the same address: the later one wins completely (printed, and used by the operands), or Deflower reports the conflict naming both lines.
- Snippet tests for both cases.

## Closing note

An included data line that overlaps an area of the including file's own loses its name and comment: the elements outside the own area are still registered, as unnamed runs, so they cover their memory (no gap in a snapshot, counted as virtual), but an operand there prints a plain address (`sta $ca24`). An included label at an address inside the own area isn't set. Between two included lines the later one wins: its elements, name and comment replace the earlier line's where they overlap, and the rest of the earlier array loses its name (`unnameIncludedArrays`); a later included label at the same address replaces an earlier included one, with its comment. So `walkable_tiles` names `$4110-$4119`, and `group_4110` is gone. Snippet `short/include-dropped-label.txt`.
