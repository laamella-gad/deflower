---
title: Move mpu6502 into a repository of its own
status: open
priority: low
labels: refactoring
---

`mpu6502/` is the Pasthon port of the Java Mpu6502 (https://github.com/laamella-gad/Mpu6502), and will replace it. It uses nothing of Deflower's: the opcode table, the assembler and source parser, the emulator, disassembler and monitor, with their own tests and `tests/functional-test.sh`.

Done when it lives in a repository of its own, Deflower uses it from there (decide how: a path next to the project, like `../lindeboom`, or Pasthon's `lib/`), and the Java repository says where it went.
