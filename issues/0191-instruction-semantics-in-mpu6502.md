---
title: Instruction semantics (registers, flags, memory access) in mpu6502's table
status: open
priority: medium
labels: cleanup
---

Architecture review, step 2 of 6 (after 0190).

mpu6502's `Instruction` has only `nr`, `name`, `cycles`, `opcode`, `illegal`, so each consumer re-encodes what an
instruction does:
- `cross_references` defines `writes`/`modifies` (`:29`); flow_analyser and finders import cross_references just for
  `changesTarget`, analysis depending on an output module;
- `c_writer` has `uses`, `defs`, `immediates`, `memoryOperands`, `implied`, `plainOpcodes`;
- `memory_map.loopStart` has its own `writesX`/`writesY` (`:39`), `c_writer.loadsX` a different `writesX`; both look
  back for an immediate index load;
- three operand formatters: `result_writer.operand`/`numericOperand`, `verifier.operandText`.

Wanted: each instruction in `mpu6502/src/mpu6502/specification.nim` carries the registers it reads and writes, the
flags it reads and sets, and its memory access (read, write, read-modify-write, flow). The sets above go; one
operand formatter; one "immediate load of a register before here" helper.

Done when: no module outside mpu6502 lists opcodes by what they do, and the snippets are unchanged.
