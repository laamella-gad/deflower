---
title: Print a run of one repeated byte as `.fill n, $xx`
status: done
labels: enhancement
---

An untyped stretch of `$00` or `$ea` prints as rows of `.byte $00, $00, ...`, pages of them for cleared buffers.
SourceGen ([0061](0061-investigate-6502bench-features.md)) finds such runs in data nobody typed and prints them as one `.FILL`.
64tass has `.fill count, value`, and mpu6502 reads it already.

Wanted: a run of one byte value, at least some length long (16?), inside an untyped or plain `byte` range, prints as
`.fill n, $xx`; a label inside it splits it. Related: [0109](0109-repeated-page-fill.md) (a repeated page, not a byte).

Done when: a short snippet shows a zero-filled buffer as `.fill`, and verify still gives 0 differ.

## Closing note

Done. `result_writer.fillLength` finds a run of 16 or more equal bytes in plain bytes (untyped ranges, `byte`
ranges without a size), up to a label, a comment or the array's end, and `printFill` prints it as `.fill n, $xx`.
Typed data stays as it is. Snippet `short/fill-runs.txt`; the large snippets' cleared buffers, sprites and `$ea`
stretches now print as `.fill`, and all still verify.
