---
title: No way to say an address setup's immediates are numbers, not an address
status: open
priority: low
labels: enhancement
---

Found in Pogo Joe (C64). `joe_collision` at `$291b` reuses the zero-page pointer `$0f/$10` (an `addr` through
`(bm_ptr), y` elsewhere) as two separate bytes: a best distance and a monster number.

```
$291b  lda #$14     ; start distance 20
       sta $0f
       lda #$00     ; no monster yet
       sta $10
```

This is four instructions in a row that load both halves of a constant into an `addr`, so Deflower treats it as an
address setup of `$0014`. It prints `lda #<temp14` / `lda #>temp14` with the zero-page label of `$14`, and adds a
reference from `$291b` to `$14` that is not real.

`refers` can only give the immediates another name. The README offers no line that says "these are numbers". The
workaround is a comment on the code line.

Wanted: a way to turn the address setup off at one instruction, e.g. `$291b refers #` or a `number` keyword, so the
immediates print as `#$14` / `#$00` and make no reference.

Done when: a `.flo` line keeps an immediate pair from being an address setup, and the README documents it.
