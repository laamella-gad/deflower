---
title: An included code entry that the program's own data line overrides still warns "code entry is data"
status: done
labels: enhancement
---

The Magic Candle has an old loader `ldr.prg` assembled for `$c000`, where the fast loader `fl.prg` also lives (`~/dev/magic_candle/re/overlays/ldr.flo`). `ldr.flo` includes `engine_labels.flo`, which includes `fl.flo` with

```
$c003 code fl_vec_set_save_end
$c006 code fl_vec_save
$c009 code fl_vec_load
$c00c code fl_vec_quit
```

In `ldr.prg` those bytes are a table, and `ldr.flo` says so (`$c003 byte[20] ldr_b_address_lo`). The output is right (the own data line wins, 0 differ, 0 gaps), but every run prints

```
warning: $c003: code entry is data
warning: $c006: code entry is data
warning: $c009: code entry is data
warning: $c00c: code entry is data
```

An included code entry that the including file covers with data was overridden on purpose, so it isn't a mistake worth a warning. Without the own data lines, the included entries traced fl's code over ldr's bytes and gave gaps, which is why those lines are there.

Related: 0141 (an included virtual range wins over the program's own code lines, the opposite direction).

Done when: an included `code` line that is dropped because the including file's own line covers its address gives no warning (or one note, "included code entry at $c003 overridden"). A `code` line of the file itself on data still warns. Snippet test with a weak included code line under a data line.

## Closing note

`analyseCodeFlow` no longer warns "code entry is data" for an included `code` line on a data line of the including file's own: the weak line lost on purpose, as an overlapped included data line does. The file's own code line on data still warns, as does an included one on data an included line declares. README now calls `code` lines in a shared include bad design: a `code` line also says the bytes are code, which only holds for the binary the file describes, so a file shared for its names should hold labels and `banked` lines, as the built-in `_names` files do. Snippet `short/included-code-under-data.txt`.
