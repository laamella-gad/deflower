---
title: Allow '-' in a size expression
status: open
priority: low
labels: enhancement
---

A size can use `*` and `+` but not `-`:

```
$9c2d byte[$9e70-$9c2d] sprite_records
```

```
line 515: expected '*', '+' or ']', found '-'
```

The range form `$9c2d-$9e70 byte sprite_records` does the same here. But a difference comes naturally when a table
runs up to the next known address: you write it as "from here to there", and the range form can't hold a count
like `byte[$9e70-$9c2d-2]`.

Found in Save New York (`~/dev/salve_rio/re/game.flo`).

Done when the size grammar has `-` with `+` (left to right, `*` still binding tighter), a negative or zero result is
the existing size error, and `README.md`'s size line and grammar copy say so. Or, if this isn't wanted, the error
mentions the range form: "use `start-end <type>` for a span".
