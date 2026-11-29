---
title: An included [until n] line on memory the program doesn't load is an error
status: done
labels: bug
---

A shared `.flo` file for an engine (names for the resident code and data) is included by the runs of the overlays that call it, which don't load the engine. Included lines on memory the program doesn't load should only give names there. A sized line does; an `[until n]` line is an error and stops the run:

```
No ascii ending in $40 at $0ace before memory the image doesn't load
No byte ending in $ff at $e14e before memory the image doesn't load
```

The Magic Candle: `~/dev/magic_candle/re/overlays/engine_labels.flo` includes the engine modules (`su0.flo` `$0ace ascii[until $40] none_text`, `su2.flo` `$e14e byte[until $ff] direction_commands`, ...), for `p01.flo` at `$5000`.

Workaround: every `until` in the engine modules was turned into a fixed size by a script (`re/tools/fix_until.py`), which loses the "up to the terminator" meaning.

Done when: an included `[until n]` line on memory the program doesn't load gives only its label (like a sized line there), no error. The top-level file's own `until` lines keep the error. Snippet test.

## Closing note

`Subject.annotate`: an included `[until n]` line that finds no terminator before memory the image doesn't load, and an included `[lengthbyte]` line on an unloaded length byte, only name the address, so the label prints as a define where it is referred to. The file's own lines keep the errors. `re/tools/fix_until.py`'s fixed sizes can go back to `until`. Snippet `short/included-until-unloaded.txt`.
