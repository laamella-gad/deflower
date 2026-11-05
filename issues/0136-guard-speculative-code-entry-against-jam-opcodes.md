---
title: Guard speculative code entries against jam opcodes and invalid decoding
status: open
priority: medium
labels: enhancement, diagnostics
---

When reverse-engineering an unfamiliar binary or exploring gaps in a snapshot, annotating addresses with `code` can easily hit data tables instead of executable routines.

Today, when an address declared as `code` actually points to arbitrary data:
1. Deflower decodes bytes sequentially until it hits an illegal opcode (`jam` / KIL opcodes: `$02`, `$12`, `$22`, etc.), an unmapped jump, or runs into another area.
2. It prints warnings (`warning: $xxxx: jam ($12), not decoded`, `instruction runs into the instruction at $yyyy`).
3. If an automated script or uninformed user annotates many speculative entry points, Deflower generates hundreds of lines of broken pseudocode, with instructions starting on data bytes or overlapping with valid code.

## Proposal

Improve Deflower's diagnostic handling and candidate validation:

1. **Suspect Entry Point Warning**: If a manual `code` entry point executes an illegal/JAM opcode or jumps into the middle of another instruction within its first few instructions, report the entry point explicitly as suspect (e.g. `warning: declared code entry at $4400 failed: executed illegal opcode $02 at $4405`).
2. **Speculative Subroutine Scanner (`deflower --find-code <file> <range>`)**:
   Provide a command or flag that searches a memory range for valid 6502 subroutine patterns:
   - Valid standard 6502 opcodes only (no illegal/jam opcodes).
   - Valid branch offsets staying within the subroutine bounds.
   - Proper control-flow termination (`RTS`, `JMP`, `RTI`).
   - Outputs candidate `.flo` lines (`$1234 code sub_1234`) for discovered subroutines.

Done when:
- Declared code entries that immediately hit illegal opcodes produce an informative warning identifying the entry point.
- A scanner or heuristic helps distinguish valid subroutines from data without manual guesswork.
