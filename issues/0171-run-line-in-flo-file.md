---
title: A run line in the .flo file: run the code, disassemble the memory after it
status: open
priority: medium
labels: enhancement
---

flower (issue 0096) runs a program and writes the memory after the run as a dump, which a `.flo` file then loads
with `deflower <dump>.bin at $0000`. That works, but the pipeline lives outside the `.flo` file: the stages are
commands to remember, the dumps files to keep, and what the run learned (issue 0170) doesn't reach the analysis.

## Proposal

A `run` line after a run's `deflower`/`load` lines runs the code on flower's machine (`flower/machine`) and the
rest of the run works on the memory after it:

```
deflower game.prg
run until $080d                    ; start: the SYS of the first BASIC line, as flower does
run from $6000 until $48f0         ; a second stage, on the memory after the first
```

- Options as flower's flags: `from` (flower's `--run`), `until` (more than one), `limit`.
- Applied in order, after the loads and before the annotations. The `.asm`, the map and verify all describe the
  memory after the last `run`.
- Disassembling the decruncher itself stays possible: a second `deflower game.prg` run in the same file, without
  `run`.
- The `flower` command stays, for finding the `until` address: run, read the report, adjust. The `.flo` line is
  where the settled result goes.

What it gives:

- One file holds the whole pipeline: no `_run.bin` to keep, no stages to remember. `--watch` reruns it on a change
  of the `run` line.
- The run's facts can feed the analysis directly, which is most of issue 0170: executed instructions as code
  entries (targets of `jmp (indirect)`, `rts` dispatch, self-modified jumps, which tracing misses), `jsr`s that
  returned elsewhere than after their operand (inline data), bytes the run modified (self-modifying code).

## Costs

- Deflower carries one more line type and the machine. The machine stays its own module, shared by both commands.
- Speed under `--watch`: a run of millions of instructions on every save is too slow. Cache the memory after the
  run (and its facts), keyed on the loaded bytes and the `run` line's options.
- Stale facts: code that ran early may be overwritten later (Raid on Bungeling Bay's `$2640`, overwritten by the
  manual's text). An executed instruction is only usable as an entry when its bytes still hold at the end.
- Stop reasons: what a `run` that stops on a jam, an unstable opcode or a `brk` is (an error, a warning), and a
  `run` with `until` that stops at the limit.

## Open questions

1. Executed instructions as code entries: always, or only when asked (a `trace` word on the `run` line)? Always
   is convenient but adds entries the user didn't write.
2. A snapshot as input: does `run` on a `.vsf` start from its registers, `$01` and VIC registers, as flower does?
3. The report (stop, registers, ROM calls, I/O): comments at the top of the `.asm`, printed like the warnings, or
   in the map?
4. Syntax: `run` with words like a `deflower` line (`from`, `until`, `limit`), and `from` meaning the start
   address here while it means an offset on `deflower`/`load` lines. Another word (`at`, `start`)?
5. Several runs' `run` lines sharing a cache, and where the cache lives (`<flo name>_out/` is cleared each run).
