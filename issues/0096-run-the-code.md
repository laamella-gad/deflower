---
title: Investigate running the subject's code to find out more than tracing can
status: done
labels: research
---

Deflower only reads the code: `FlowAnalyser` follows the control flow statically, from the entry points. Some things can only be found out by running it:

- **Decrunchers and unpackers.** A crunched `.prg` holds a small decruncher and a block of packed data. Tracing finds the decruncher, and the rest looks like data. `3dgolf.prg` is like this: its `start` at `$080d` copies the decruncher to `$0100` and `$00f7`, changes its own operands while copying the packed data, and jumps to `$0116`, where tracing stops, since that memory isn't loaded. The `3dgolf_snap` snapshot was taken after it ran. Running the decruncher until it jumps to the unpacked program gives the real program in memory, without needing a VICE snapshot.
- **Code that is copied before it runs.** The decruncher in `3dgolf_snap` runs from `$0100`, copied there by `decrunch`. In general, code moved to its run address (to the stack page, under the ROMs, to a cartridge area) is traced at the address it is loaded at, where it doesn't run.
- **Indirect jumps and dispatch tables.** `jmp (vector)` and the `pha`/`pha`/`rts` trick go wherever the program puts the address at run time. Static tracing only follows a `jmp (indirect)` through the address the image holds.
- **Self-modifying code.** An instruction whose operand (or opcode) is written by the program does something other than what the image shows. [0106](0106-self-modifying-code.md) points out the operands; [0115](0115-code-that-overwrites-instructions.md) is about whole instructions.
- **Inline data after a jsr** ([0068](0068-inline-data-after-jsr.md)). Running a call shows where it returns to, so a routine's parameter list could be suggested instead of written by hand.

mpu6502 already has a CPU core: `Mpu6502` with a `step()` and a `Bus` interface (`read`, `write`, `peek`). A `Bus` over `Subject.memory` is enough to start.

## To decide

- **What to run, and until when.** From a `.flo` entry point, until a condition: a jump to an address (`run $080d until $2cd0`), a number of instructions or cycles, a jam, or reaching an address outside the area it started in. Without a limit, a main loop runs forever.
- **What the result is used for.**
  - Replace the image with the memory after the run (unpack, then disassemble the unpacked program).
  - Or only record what happened and feed it to the analysis: which addresses executed (code for sure), which were read or written as data, the targets of indirect jumps and `rts` dispatch, where each `jsr` returned to, which instructions were changed by the program.
  - Or both, as separate steps.
- **The machine around the CPU.** Most code touches I/O, the KERNAL and interrupts. A bare `Bus` over RAM is enough for a decruncher, which usually only banks `$01`. More than that means ROM images (licensing), I/O registers that return something plausible (raster line, CIA timers, the keyboard), and interrupts. Where to stop, and whether to use VICE (its monitor or remote protocol) instead of emulating in Deflower.
- **Snapshots.** A `.vsf` snapshot also holds the CPU registers and the I/O state, not only RAM, so it could resume where it was taken. Deflower reads `C64MEM`, `MAINCPU`, `VIC-II` and the CIAs (for `--init`), but not the SID or the drive.
- **How the `.flo` file says it.** A `run` line, or a `deflower` variant that runs first and disassembles the result; how the result's memory then relates to the original file's addresses and to `Verifier`'s comparison.
- **Determinism.** The output should stay the same from run to run in the watcher loop, so no wall-clock time or random input.
- **mpu6502.** Whether its core is complete and correct enough (undocumented opcodes, decimal mode, cycle counts). It also needs a way to record executed addresses and memory accesses.

## Requirements from Raid on Bungeling Bay (`~/dev/raidbb`)

Two packed files on `disk/RAIDONBB.D64` needed running before they could be disassembled. Deflower couldn't do that, so it was done outside Deflower, which is what this issue should make unnecessary.

- `upic.prg` (loads `$0801-$1946`, `SYS 2061`). `$080d` copies `$18ba-$18ee` to `$00fc` and jumps to `$1829`. The depacker unpacks `$0801-$3171` and then jumps back to `$080d`, which is now the unpacked program: a bitmap viewer that ends in `jmp *` at `$096b`.
- `main.prg` (loads `$0801`, `SYS 2059`) is packed twice:
  - Stage 1: `$080b` does `sei`, `inc $01`, copies a depacker to `$00f0`, then `jmp $014e`. It unpacks the crack's intro and reader code to `$1f00-` and the packed game.
  - Stage 2: on RUN/STOP, `$2640` moves the packed data (`dec` of its own operands at `$2645`/`$2648`), copies the depacker to `$00fc` and `jmp $0111`. That depacker unpacks the game and ends with `jmp $48f0`.
  - The manual text the reader shows (`$26bd-$3f8f`, screen codes, `$9f` line breaks, `$63 n c` runs) is still packed after stage 1.

What would have been enough:

1. **Run from an address until a stop condition**, in the `.flo` file, starting from the loaded image. Stop conditions:
   - the PC reaches an address (`run $080d until $080d` needs "after at least one instruction");
   - the PC lands on a byte written during the run, as a generic "jumped into unpacked code";
   - an instruction limit as a safety net, which is an error that reports the PC and the loop it was stuck in.
2. **Stages.** Run again from where the last run stopped (`run $2640 until $48f0` after stage 1), keeping the memory.
3. **The result as the image.** Disassemble the memory after the run in the same `.flo` file, with `export` working on it. Optionally also write it out as a `.prg` of a range or of the written area.
4. **Report** in the `--init` style: the final PC, cycles, the written ranges, the banking (`$01`), which KERNAL entries were called, and which I/O registers were read and written.
5. **A minimal machine.**
   - RAM with `$01` banking (both depackers `inc $01` to run under the ROMs).
   - Code on the stack page and in zero page.
   - Self-modifying operands.
   - KERNAL calls stubbed as an immediate `rts`, listed in the report. Seen: `$ffd2`, `$fda3`, `$e536`, `$e544`.
   - I/O reads that return a fixed value, with no ROM images.
   - Code that waits for the raster, a key or an IRQ will not finish under this. That is the point where a VICE snapshot is still the answer, and the error should say so (stuck at address X, reading `$d012`).
6. **Deterministic**, as in "To decide".

The intro itself (title, helicopter animation) and the reader waiting for keys can't be reached this way. Those still come from snapshots.

Done when: an experiment unpacks `3dgolf.prg` by running its decruncher, the result compared with the `3dgolf_snap` snapshot's memory, and follow-up issues filed for what is worth building.

## Closing note

Done as a separate command, `flower` (it runs a flow of code), the package's second executable, with its own help
(`src/flower/help.txt`) and a README section. Decisions, with the user:

- Not a `.flo` line: flower runs a `.prg`, `.bin`, `.crt` or `.vsf` and writes the 64K after the run as a `.bin`
  dump, which a `.flo` file loads with a plain `deflower <dump>.bin at $0000`. Stages are flower run again on its
  own dump. A `.prg` wasn't the right output: it should load and run, which memory after a run doesn't.
- Flags, like deflower's (`--run`, `--until`, `--limit`, `-o`, and the image options as `--bank`/`--at`/`--from`/
  `--size`). It isn't only for unpackers: without `--until`, the instruction limit is a normal stop.
- The CPU is mpu6502's new `cpu` module, a port of the Java `Mpu6502` with its flaws fixed (the PC wraps; IRQ/NMI
  push the PC, BRK the address after its padding byte; PLP/RTI keep B clear) and the stable illegal opcodes added.
  Klaus Dormann's functional test passes, decimal mode included (`mpu6502/tests/test_cpu.nim`).
- The machine (`src/flower/machine.nim`): RAM banked by `$00`/`$01`; no ROM images, a jump into a banked-in ROM
  returns as an `rts` and is listed; I/O remembers writes, the raster follows the cycles (so raster waits finish),
  `$dc01` reads `$ff`; no interrupts. The report lists the stop, registers, banking, executed/written/ROM-read
  ranges, ROM calls, I/O registers, and at the limit the loop of the last 256 instructions and what it reads.

Results:

- `upic.prg --until '$080d'`: 394392 instructions, 34 ms; `$0801-$3171` equals the hand-made `upic_unpacked.prg`.
- `main.prg`: stage 1 (its first BASIC line's SYS; the stub's next link is bad, hence `initializer.firstSys`) ends
  in the reader's key loop (`reading $dc01`) at the limit; stage 2 is the dump `--at 0 --run '$6000' --until
  '$48f0'` (the crack's mover at `$6000`, not `$2640`, which stage 1 has overwritten with the manual). The code at
  `$48f0` is there; the differences with `raidbb.vsf` are the game's own state (that snapshot reuses `$48f0` as a
  buffer).
- `3dgolf.prg --until '$2cd0'` (the decruncher's `jmp $2cd0` at `$01a3`): 80% of `$0800-$ffff` equals the
  `3dgolf_snap` snapshot; the rest is the screen at `$4400`, the bitmap from `$6000` and variables the game changed
  before the snapshot. Without `--until` it runs on into the game.

Follow-ups: [0185](0185-flower-interrupts-and-input.md) (interrupts, keys), [0186](0186-flower-facts-for-the-flo-file.md)
(what the run found, as `.flo` lines), [0187](0187-run-line-in-flo-file.md) (a `run` line in the `.flo` file).

