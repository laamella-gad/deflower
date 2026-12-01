---
title: Instruction semantics (registers, flags, memory access) in mpu6502's table
status: done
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

## Closing note

mpu6502's `Instruction` (`specification.nim`) now carries `registersRead`/`registersWritten` (`set[Register]`, A, X,
Y, S), `flagsRead`/`flagsWritten` (`set[Flag]`, C, Z, I, D, V, N) and `memoryAccess` (`MemoryAccess`: None, Read,
Write, ReadModifyWrite, Flow), from one case over the opcodes adjusted by the addressing mode (indexing reads X or Y,
accumulator and immediate modes touch no memory). The illegal opcodes are in: SLO/RLA/SRE/RRA/DCP/ISC as their two
halves, SAX, LAX (`lax #` reads A too), ANC, ALR, ARR, AXS, LAS, XAA, AHX/SHX/SHY/TAS. `test_specification` checks
every stable instruction against the emulator: registers and flags it doesn't write stay, perturbing the ones it
doesn't read changes nothing, and the effective address is read, written or both as declared. `operandSyntax(mode,
byteOperand, wordOperand)` is the one operand formatter; `result_writer.numericOperand`/`namedOperand`/`operandText`
and `verifier.operandText` fill it in (`result_writer.operand` is gone).

Gone: `cross_references`' `writes`/`modifies` (`kind` reads `memoryAccess`), `changesTarget` moved to `subject`, so
flow_analyser and finders no longer import cross_references; c_writer's `uses`/`defs` (the table's flags, restricted
to C, Z, N, V), its own `Flag`, `immediates`/`memoryOperands`/`implied` (`translatable` now asks whether m6502.h has
the macro, `name_imm`/`name_mem`/`name_a`/`name`, which gives the same set) and `plainOpcodes` (`plain` returns none
where there is no plain C); `memory_map.loopStart` with its `writesX`/`writesY`, and `c_writer.loadsX`'s walk, for
`subject.immediateLoadBefore` (with `instructionBefore` moved there and `isImmediateLoad`); flow_analyser's
`branchFlags` (two branches are opposite when they read the same flag). `bankedTarget` and `loopArrays` read
`MemoryAccess.Flow` instead of listing jsr/jmp. `c_writer.headerNames` now finds m6502.h's functions too, not only
its macros (it missed `inc_mem` and the like), which `translatable` needs.

Kept: the control-flow dispatch on jmp/jsr/rts/rti/brk and the branch opcodes (flow_analyser, `endsFlow`,
initializer), the push/pull counting for stack depth (c_writer, initializer: the table has no stack delta),
finders' load/store pairing (a pattern, not semantics), memory_map's loop shapes, and in c_writer the branch
conditions and the plain C texts, which are C translation.

One expectation changed, `large/3dgolf_snap.txt`'s map: `$040d-$0414 indexed by $bbc9 ..., $bbf2 with y $00-$06`.
The old `loopStart` looked back four instructions only; the loop at `$bbf2` has its `ldy #$00` five back, past two
`lda`/`sta` pairs, so y does start at 0 there.
