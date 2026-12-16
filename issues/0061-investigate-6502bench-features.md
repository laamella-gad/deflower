---
title: Investigate 6502bench SourceGen for features worth adopting
status: done
labels: research
---

[6502bench SourceGen](https://6502bench.com/) is an interactive 6502 disassembler with a code-tracing model close to deflower's (start from entry points, follow control flow, mark the rest as data by hand) and 64tass among its output targets. Worth reading through for ideas (see also the range-end comparison in [0007](0007-range-end-off-by-one.md)).

Starting points, from memory, to verify against its manual:
- Operand formatting: choosing how an operand is shown (hex, decimal, symbol, the high or low part of a symbol; related to [0034](0034-support-hi-lo-byte-extraction-operators.md)).
- Platform symbol files: ready-made labels for system ROM and I/O addresses (for the C64: KERNAL, VIC-II, SID).
- Visualizations of bitmaps and sprites (related to [0020](0020-pretty-data-formats.md)).
- Extension scripts that handle inline data after a `JSR`, and other code idioms.
- Local variable tables for zero page, and project notes.
- Automatic string detection and how it picks the string directive (related to [0047](0047-null-and-ptext-string-directives.md)).
- How it keeps generated output reassembling to the original bytes for each assembler.

Done when: a short list of SourceGen features worth having, each either filed as a new issue or linked to an existing one, with the rest dismissed in a sentence each.

## Closing note

Read against SourceGen's manual (https://6502bench.com/sgmanual/: editors, analysis, advanced, codegen,
visualization). Worth having, filed:
- Operand number formats (hex, decimal, binary, character): [0190](0190-operand-number-format.md). Symbol parts
  are done: `#<`/`#>` ([0034](0034-support-hi-lo-byte-extraction-operators.md)) and `refers`
  ([0162](0162-selfmod-immediate-operand.md)).
- Local variable tables, zero-page names per routine: [0191](0191-zero-page-names-per-routine.md).
- `.FILL` for runs of one byte found by the data analysis: [0192](0192-fill-runs-of-one-byte.md), next to
  [0109](0109-repeated-page-fill.md).
- A VICE label file: [0193](0193-vice-label-file.md).

Already here or open:
- Platform symbol files: the built-in `c64*.flo` includes and banked names.
- Inline data after a `JSR`: [0068](0068-inline-data-after-jsr.md)'s parameter lists cover what SourceGen's
  extension scripts mostly do.
- Big-endian words: [0116](0116-big-endian-words.md).
- DCI strings, the last character's bit 7 flipped: [0093](0093-more-terminated-data-shapes.md).
- Bitmaps, sprites and fonts: [0020](0020-pretty-data-formats.md) and [0080](0080-show-memory-as-screen-text-and-glyphs.md).
- Address regions and overlays: [0069](0069-one-label-per-address-ignores-banking.md), [0151](0151-overlay-disassembly-with-base-snapshot-symbols.md),
  [0173](0173-follow-the-processor-port.md).
- Weak references, where a dropped name falls back to a number: [0166](0166-dropped-included-label-still-used.md).
- Uninitialised and junk memory: the skeleton's `untouched_`/`unused_` virtual ranges ([0103](0103-init-marks-used-memory-untouched.md)).
- Reassembly checks: `--verify`.

Dismissed:
- Notes, coloured and never in the output: `;` comments in the `.flo` file do this.
- Long-comment formatting tags (`[box]`, `[hr]`): the `.asm` is plain text.
- Reversed strings and two-byte length prefixes: no C64 program seen so far uses them.
- Non-addressable regions: `from`/`at`/`size` already skip headers.
- Analyzer tags that stop code or disregard an operand: data lines stop the trace, and self-modified operands
  print as numbers.
- Extension scripts in general: the `.flo` file has no code, by design.
- Configurable auto-label prefixes, the label localizer and reserved-name suffixes: the auto labels and `_` locals
  already follow 64tass ([0084](0084-local-labels.md), [0091](0091-name-local-labels-by-role.md)).
- HTML/CSV export and other assemblers: 64tass only, by design.
- Analysis not stored, recomputed on load: Deflower recomputes everything each run already.
- 65816 data banks: 6502 only.

