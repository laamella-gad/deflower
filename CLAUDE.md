# CLAUDE.md

Guidance for Claude Code in this repository.

## Rules

- Commit after every change, once its checks pass (leave out files you didn't write).
- Always check generated output with the snippet tests (`tests/SnippetTests.pst`).
- `README.md` is the user manual, the only user documentation: building, the command line, the whole `.flo` format and the output. Keep it up to date with every change a user can see, and `src/help.txt` (`--help`, compiled in) in step with it. No long doc comments in the code.
- Never edit the generated parser files in `src/flo/`; regenerate them (below).

## Purpose

Deflower semi-automatically disassembles 6502 binaries. It traces the code from entry points; the user supplies the rest in a `.flo` file (labels, comments, data types, more code entries), so the work is a loop: run, read the output, annotate, run again (`./deflower --watch --verify <file.flo>`). `flower` runs a program on an emulator first, for packed code.

## Language and layout

Turbo Pasthon ("Pasthon", `.pst`; see the user-wide CLAUDE.md), release v0.23.1. Use that release's compiler: locally `PST=~/dev/pst-v0.23.1/pst`, as `~/dev/turbo_pasthon/build/pst` may be a later, incompatible version.

- `Deflower.pst` is the program, `Flower.pst` the emulator program; their units are in `src/`.
- `mpu6502/` is a port of the user's Java library Mpu6502 (https://github.com/laamella-gad/Mpu6502), with its names, and will replace it: the opcode table (`Specification`, each `Instruction` with what it reads and writes, checked against the emulator by `mpu6502/tests/Semantics.pst`), the assembler (`Assemblers`), the 64tass-style source parser (`SourceParser`), the emulator (`Emulator`, `Mpu6502[B: Bus]`, `Buses`, `OnlyMemoryBuses`; the stable illegal opcodes too), `Disassemblers` and `Monitors`. It uses nothing of Deflower's.
- A unit can't export a type of its own name, so units are named in the plural (`Subjects` holds `Subject`).
- File system paths are Pasthon's `Path`: command-line arguments become one where they come in; a file name in a `.flo` file stays text until it is resolved against the `.flo` file's directory.

## Commands

- Build: `./deflower` and `./flower` build `bin/deflower` and `bin/flower` (ignored by git) with `pst release` when missing or older than a source, then run them. `PST` names the compiler; by default `pst` on the path, else `../turbo_pasthon/build/pst`.
- Unit tests: `pst test . -r` (the `test` blocks in the units and `tests/*.pst`), each unit's in its own directory, so their paths are relative to it.
- Snippet tests: `pst run tests/SnippetTests.pst` from the project root, on a built `bin/deflower`; `-- TEXT` runs the files with TEXT in their path, `-- --program PATH` another build.
- Other tests: `tests/M6502Header.pst` compiles and runs m6502.h's own tests (`tests/c/test_m6502.c`) with gcc. `mpu6502/tests/functional-test.sh` runs Klaus Dormann's 6502 functional test on the emulator, downloading the GPL binary into the ignored `mpu6502/tests/klaus/` the first time.
- Format: `pst fmt . -r` (it leaves the generated files alone).
- Parser: `tools/flo.sh` builds Lindeboom's Pasthon version (the user's parser generator, sources in `LINDEBOOM_SRC`, default `../lindeboom`; it must be on the same Pasthon release) and generates `src/flo/FloTree.pst`, `FloLexer.pst`, `FloParser.pst` and `lindeboomRuntime/` from `src/flo/flo.ldb`. `tests/Grammar.pst` fails when they differ from a fresh generation (skipped without Lindeboom's sources) or when `README.md`'s copy of the grammar differs.
- Built-in files: `src/BuiltIns.pst` embeds `src/help.txt`, `src/c/m6502.h` and the `.flo` files of `src/includes/`; a new include needs a line there. `Flowers` embeds `src/flower/help.txt`.
- CI (`.github/workflows/ci.yml`): on every push it downloads Pasthon's v0.23.1 release, builds both programs and their `.exe`s, checks the formatting and runs the unit and snippet tests on Linux (the grammar test skips itself there). A Windows runner runs `tools/smoke.sh` (every `.flo` file in `tests/resources` with `--verify`) with the `.exe`s and diffs the results with the Linux build's; Wine can't stand in, as it has no `icu.dll`. A `v*` tag publishes them as a GitHub release.

## Architecture

The pipeline: **`.flo` file → parse → memory image + annotations → code-flow analysis → output**. `Command` is the command line (`Command.command(args)` returns the exit code). Errors that stop a run are `Result`s; `Subject.errors` only skips a run's output.

- **Parse** (`FloReader.readFlo`): the Lindeboom parser reads the `.flo` file into a tree, `FloStatements` (`build`) turns each statement into a `Statement`, and `FloReader` resolves includes and blocks into one `DeflowerRun` per `deflower` line (`FloLines`: the `ImageFile`, its `load`s, its `Annotation`s with their `origin`, own or included). It reads only `.flo` files. `FloStatements.describe` rewords syntax errors, naming the parts as `README.md` does.
- **Apply** (`Runner.configure`): per run a `Subject`; `Runner.loadFiles` loads the files into its `Image` (via `Loaders`: `.prg`, `.bin`, `.vsf`, `.crt`), then `Annotators.annotate` applies the banked lines first, then the own lines, then the included ones, which only fill in what is free; `settleAnnotations` ends it, and the runs share labels (`shareLabels`).
- **`Subjects`**: the `Subject`, a plain record passed as `var`: the `Image`, the 64K `Location`s (each with its `Area`, `Label`, comment, banked name), the `codeEntries` stack, the routines' parameters, the `refers` names, the exports, the `facts` (`Findings.Facts`) and the `diagnostics` (`Warnings`). Labels and areas carry an `Origin` (`wins`). `registerArea` reports a conflicting area as an error; `replaceArea` rewrites a changed one.
- **`Area`**: one data element or instruction (`opcode` -1 for data), a value (`sameArea` compares addresses). Each address belongs to at most one area: address ownership is the analyser's main signal.
- **`FlowAnalyser`** (`analyseCodeFlows`, a `Tracer`): pops entry points (`CodeEntry`, which records where the flow came from, for the warnings) and follows control flow with mpu6502's table. It stops at covered or unloaded memory, decides branches the instruction before decides, and keeps BIT-skip hidden entries (`Facts.hiddenEntries`).
- **`Finders`**, after tracing: `findZeroPagePointers`, `findAddressSetups`, `resolveRefersNames`, `dropSelfModifiedAutoLabels`, `findRoutineStarts`, `findCopyLoops` (the `load` hints).
- **`Operands`** decides once what each operand, `.addr` or `.rta` refers to (`resolveOperand`), drops unused included names (`dropUnusedIncludes`) and marks the banked names used.
- **`Runner.run`** analyses every subject, then, per `.flo` file, recreates `<flo name>_out/` (with `keepOnError` only when no subject has errors) and writes per subject `ResultWriter.writeAssembly` (`AssemblyWriter`, on `LineEmitter`), the exports, the `.map` (`MemoryMap`), the `.vs` (`viceLabels`), with `--c` the C (`CWriters`: `layoutC`, `writeC`), and with verify on `Verifier.verify`. It returns an `Outcome`.
- **Other commands**: `Initializer` (`--init`), `Look` (`--dump`, `--find`, `--strings`, `--info`; `Look.takeImage`, `Loaders.readMemoryImage`), `VicRegisters`, `SnapshotInfo`, `Watchers` (`--watch`, polling, Ctrl-C through Pasthon's `Signals`), and for flower `Flowers` and `Machines`.
- **`Snapshots`** parses VICE snapshots: `C64MEM`, `C128MEM`, `Cpu` (`MAINCPU`, `MAINC64CPU`), `VicII` (`VIC-II` 1.3, `VIC-IISC` 1.4), `Cia`; other modules are `Unread` (`unreadReason`).
- **`Hex`** formats hex; whole files are read and written with `Files` (`readText`, `writeBytes`, ... on a `Path`), and `Disk.filesIn` reads files by name for the assembler.

To add `.flo` syntax: change `src/flo/flo.ldb`, run `tools/flo.sh`, then `build` and `describe` in `FloStatements`, `FloReader`, `Annotation` and `annotate`, the format and grammar sections of `README.md`, and `src/help.txt`.

## Snippet tests

`tests/SnippetTests.pst` runs the files in `tests/snippets/` with Pasthon's `Snippets` library; the first directory of a file's path says its kind.

- A file: an optional description between `>>>` and `<<<`, the input parts separated by `===` lines, a `^^^` line, the three expectations separated by `~~~` lines, a closing `vvv` line. The expectations: what Deflower printed (stdout and stderr, paths relative to the `.flo` file), the `.asm` files (under `--- <name>` when there are several, as for several runs or an exported `.asm`; empty when the run had errors), and the other output files under `--- <name>` (`.map`, `.vs`, `.h` as text, exported binaries as hex). Verify is on.
- `short/` (one per feature or bug, errors in `short/invalid/`): 64tass assembly assembled into `test.prg` (empty when the `.flo` fails before loading), then `test.flo`, then more files each starting with `; file: <name>`. Every `.asm` must reassemble to the bytes its run loads, or the test fails outright.
- `large/`: a `.flo` path in `tests/resources/`, run on a temporary copy.
- `c/`: short snippets with `--c`; the second expectation is the `.c`, which must compile with gcc (`-std=c99 -Wall -Wextra -Werror -Wno-unused-label`).
- `init/`, `dump/`, `find/`, `info/`, `strings/`: a file in `tests/resources/` and the flag's arguments.
- `flower/`: assembly (and `; file:` parts), then flower's arguments; expects its output with `exit N` and the dump's 16-byte lines that differ from the input.
- A changed snippet file in a diff means the output changed: review it like a test failure. To accept a new or changed expectation, delete from the `^^^` line on and rerun (or set `REGENERATE_EXPECTATIONS` for all); the test writes the output and fails once.
- A short snippet's `.asm` can be checked with 64tass too: `64tass -q -b -o x.bin test.asm` must equal `test.prg` minus its load address (`-i` for illegal opcodes).

## Issues

`issues/NNNN-slug.md` (frontmatter `title`/`status`/`priority`/`labels`, priority `low`/`medium`/`high`); `issues/README.md` describes the format, `issues/open` lists the open ones. To close one, set `status: done`, remove `priority` and add a "## Closing note".
