---
title: Name the code line when its flow runs into a jam
status: done
labels: enhancement, diagnostics
---

A `code` line on data makes the tracer decode garbage until it hits a jam opcode (`$02`, `$12`, ...), another area or unloaded memory. The warnings name where that happens, but the jam warning doesn't say which flow got there:

```
warning: $4405: jam ($02), not decoded
```

(`flow_analyser.nim`, the `jam` warning.) With many `code` lines it takes a search to find which one is wrong. The flow warnings (`warnFlow`) already name the instruction the flow came from. The jam warning doesn't.

## Proposal

Name the `code` line the flow started from, for the jam warning and maybe the "runs into" ones:

```
warning: $4405: jam ($02), not decoded, in the flow from the code line at $4400
```

That needs the entry of each flow, which `CodeEntry` could carry along with the instruction it came from.

The `--find-code` scanner from the first version of this issue is now 0154.

Done when:
- A jam warning names the `code` line (or the entry) its flow started from.
- A short snippet shows it.

## Closing note

`flow_analyser` records for each decoded instruction the code line its flow started from (`Subject.flowRoots`,
passed on through jumps, calls and fall-throughs). The jam warning and the two "the instruction runs ..."
warnings end in `, in the flow from the code line at $xxxx`, except when the code line is the spot itself. Snippet
`short/jam-names-code-line.txt`; `branchwrap` and `unloaded` gained the suffix.

