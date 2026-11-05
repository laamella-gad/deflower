---
title: IndexDefect on large .flo files with many code entry points
status: open
priority: high
labels: bug, crash
---

Deflower crashes with an unhandled `IndexDefect` exception when processing certain `.flo` files that define many code entry points (300+).

## Error

```
IndexDefect: index -41 not in 0 .. 65535
```

The negative index (`-41`) indicates an address/index calculation that underflows, likely from subtracting one address from another in the wrong order, or from an overflow/underflow in a fixed-size buffer.

## Affected Files

5 out of 51 Pool of Radiance C64 ROM files fail:

- `HEADXX` (15,207 bytes)
- `SECSET07`
- `SPELLN00`
- `SQRDATA05` (2,857 bytes — smallest failing file)
- `SECSET02`

These files have 300+ code entry points defined in the `.flo` file.

## Reproduction

1. Extract a binary file from a C64 EasyFlash cartridge ROM (e.g., `HEADXX.bin`, 15,207 bytes).
2. Create a `.flo` file with hundreds of code entry points:

```
deflower HEADXX.bin at $0000
$0000 code func_0000
$0004 code func_0004
$0010 code func_0010
... (300+ more code entries)
$3ABB-$3B66 byte data_section
```

3. Run `deflower HEADXX.flo`.

## Workaround

Removing most code entry points and keeping only a minimal `.flo` (just the `deflower` line and a data section) allows Deflower to process the file successfully.

## Suspected Cause

The flow analyzer may be computing an address that underflows when:

- A code entry point's traced instructions reference addresses outside the loaded binary.
- The number of code entry points exceeds some internal buffer or array size.
- Cross-references between many code regions cause an index calculation to go negative.

The `IndexDefect` exception comes from Nim's standard library — it's raised when array indexing goes out of bounds.

## Expected Behavior

Deflower should either:

1. Handle the error gracefully with a clear error message pointing to the problematic entry point.
2. Process the file successfully regardless of the number of code entry points.

## Environment

Deflower built from source (commit `d47cbc7`), Nim compiler, Linux x86_64.

## Root Cause Identified

The negative index (`-41`) occurs when code is declared near address `$0000` (in the reproduction: `deflower HEADXX.bin at $0000`).

When instructions in that region contain backward relative branches (for example, a branch with offset `$D7` / `-41` bytes), or when address calculations in the flow analyser compute an address offset backwards past address `$0000`, the subtraction underflows below zero (`0 - 41 = -41`). Because Nim arrays for 64K memory are typed `array[0 .. 65535, MemoryLocation]`, accessing array index `-41` triggers an unhandled `IndexDefect`.

Fix: enforce 16-bit modulo wrapping `(addr and 0xFFFF)` across all relative branch destinations and address offset arithmetic in `flow_analyser.nim`, ensuring addresses wrap cleanly within `0 .. 65535`.

Done when:
- The root cause of the negative index is identified and fixed.
- Large `.flo` files with 300+ code entry points are processed without crash.
- A test snippet covers this scenario (or the affected Pool of Radiance files are used as test cases).
