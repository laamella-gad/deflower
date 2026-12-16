---
title: Find code candidates in a range with --find-code
status: open
priority: low
labels: enhancement, research
---

Split from 0152. A gap in the output is code nobody found yet, or data. `--strings` lists the stretches that read as text; a similar tool could list the places that read as code, as candidates to check by hand.

```sh
deflower --find-code <file> [<options>] <start>-<end>
```

printing pastable lines (`$1234 code sub_1234`), like `--strings`.

Heuristics to try:
- documented opcodes only, no jams;
- branches that stay inside the candidate;
- the candidate ends in `rts`, `rti` or `jmp` before it runs into anything;
- extra weight for a candidate whose address is a `jsr`/`jmp` operand elsewhere, or appears in an `addr`/`rta`/lo-hi table (what `--find` looks for).

To decide: the heuristics and their thresholds (try them on the large snippets' gaps), and whether the candidates include those inside other candidates.

Done when:
- `--find-code` lists candidates with few false hits on the large snippets' binaries.
- Snippets under `find-code/`, README.md and help.txt.
