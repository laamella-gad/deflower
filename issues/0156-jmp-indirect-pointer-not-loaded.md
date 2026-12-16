---
title: jmp (ptr) with a pointer in memory the image doesn't load emits the pointer as data and fails verify
status: done
labels: bug
---

A `jmp ($0316)` in a program that doesn't load `$0316` (and doesn't include `c64_system.flo`, which would declare `brk_vector` virtual) prints the pointer as loaded data:

```
*=$0316
a0316:
		.addr	cpu_port_direction
```

and `--verify` then fails:

```
differ $0316 expected nothing got $00
differ $0317 expected nothing got $00
```

Seen on The Magic Candle's engine (`~/dev/magic_candle/re/engine/engine.flo`, `jmp (a0316)` at `$9c20`), which includes `c64_zeropage.flo`, `c64_io.flo` and `c64_kernal.flo` but not `c64_system.flo`, as the program's own code runs in `$0800`.

Cause: `flow_analyser.nim` (the `Opcode.JMP` indirect case) calls `subject.markFree(addrLocation, dtAddr)` whether or not the pointer's bytes are loaded. The comment there already says a pointer the image doesn't load holds no address to follow; it only skips the follow, not the area.

Done when:
- A pointer in memory the image doesn't load becomes a virtual `addr` (or only a label, like any other operand into unloaded memory), so the output reassembles and verifies.
- The same for the page-wrap case (issue 0155), which marks two `dtByte`s.
- A snippet test.

## Closing note

`markFree` in `flow_analyser.nim` only marks a pointer as data when the image loads its bytes. A pointer in memory the image doesn't load only gets its label, printed as a define, like any other operand into unloaded memory (`a0316 = $0316`), so the output reassembles and verifies. The same for each of the two `.byte`s of a `jmp ($xxff)`. Snippet `short/jmpindirectunloaded.txt`.
