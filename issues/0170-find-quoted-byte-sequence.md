---
title: --find rejects a byte sequence given as one argument, as the README shows it
status: done
labels: bug
---

The README (`### Searching: --find`) shows `--find game.prg '$a9 $00 $8d'`, but a quoted sequence fails:

```
$ deflower --find p99.prg at '$5000' '$4c $8f $50'
Not a number: $4c $8f $50, expected e.g. $c540 or $a9 $00
```

The same bytes as separate arguments work (`'$4c' '$8f' '$50'` finds `$5025`). The error message's own example (`$a9 $00`) is the form it rejects. Seen on The Magic Candle combat overlay (`~/dev/magic_candle/re/overlays/p99.prg`).

Done when a single argument holding space-separated bytes is read as a byte sequence (as the README and the message say), or the README and the message show the separate-argument form. A test for the chosen form.

## Closing note

`look.find` splits each pattern argument on whitespace before reading it, so `'$a9 $00 $8d'` and `'$a9' '$00' '$8d'` find the same bytes, as the README and the error message say; one word that is an address is still an address. The README shows both forms. The snippet runner splits its arguments on spaces, so the test is in `tests/test_command.nim`: both forms give the same hit on 3dgolf_snap.
