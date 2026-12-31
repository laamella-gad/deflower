# Deflower

Deflower semi-automatically disassembles 6502 binaries, made for the Commodore 64. It traces the code by itself, following the control flow from the entry points you give it. You supply the rest: labels, comments, and what the data is (text, bytes, words, address tables, more code entries). Those annotations live in a `.flo` file, and the work is a loop: run Deflower, read the output, annotate, run again. The output is an assembly file for [64tass](https://tass64.sourceforge.net/) that assembles back to the same bytes.

## Building

Each release has ready-made executables for Linux and Windows (x86-64): `deflower-linux-x86_64.tar.gz` and `deflower-windows-x86_64.zip`, each with `deflower` and `flower` ([Running the code](#running-the-code-flower)). The Windows ones need Windows 10 (version 1903) or later.

Deflower is written in [Turbo Pasthon](https://github.com/matozoid/turbo_pasthon), [release v0.23.1](https://github.com/matozoid/turbo_pasthon/releases/tag/v0.23.1), and needs nothing else. `PST` names the compiler; by default `pst` on the path, else `../turbo_pasthon/build/pst`.

- `pst release Deflower.pst -o bin/deflower` and `pst release Flower.pst -o bin/flower` write the executables; `--target windows -o bin/deflower.exe` the Windows ones.
- The `./deflower` and `./flower` scripts run them from anywhere, and rebuild them first when they are missing or a source is newer.
- `pst test . -r` runs the unit tests, and `pst run tests/SnippetTests.pst` the snippet tests, on a built `bin/deflower` and `bin/flower`; the C ones need gcc.
- `tools/flo.sh` regenerates the `.flo` parser from its grammar, `src/flo/flo.ldb`, with [Lindeboom](https://github.com/laamella-gad/lindeboom)'s Pasthon version (its sources in `LINDEBOOM_SRC`, else next to this project, on the same Pasthon release). The generated parser and Lindeboom's runtime are committed in `src/flo/`, so building needs no Lindeboom; a test fails when they are out of date with the grammar.
- `src/help.txt`, `src/flower/help.txt`, `src/c/m6502.h` and the built-in `.flo` files of `src/includes/` are compiled in.

## Getting started

1. `./deflower --init game.prg` (or a VICE snapshot, `game.vsf`) writes `game.flo` next to it: a skeleton with what can be read from the file, as comments, then the `deflower` line, `code` lines for the entry points it found, and the matching includes.
2. `./deflower --watch --verify game.flo` runs the disassembly, writes `game_out/game.asm`, and runs it again whenever you save `game.flo`.
3. Read `game_out/game.asm`, the warnings and the verify report. Add labels, comments, data types and code entries to `game.flo`, and save.
4. A packed program (a cruncher's decruncher and a block of packed data) has to run before there is anything to disassemble: `./flower game.prg --until '$080d'` runs it until the PC gets to `$080d` and writes the memory then as `game_run.bin`, for a `deflower game_run.bin at $0000` line. See [Running the code](#running-the-code-flower).
5. To see what the bytes are, use Deflower's own commands rather than a hex dumper or a script: `--dump` shows a range as hex, PETSCII and screen codes (verify's `gap` lines paste into it), `--find` finds the references to an address or a byte sequence, and `--strings` finds text, as lines for the `.flo` file. See [Looking at the bytes](#looking-at-the-bytes---dump).

A disassembly reassembles to the original bytes when it verifies with 0 differ, and is complete when it also has 0 gaps: every loaded byte is code or declared data. That isn't the end, though: the goal is to understand the program, so name its routines and variables, type its data and explain what it does.

## The command line

```
deflower [--verify] [--watch] [--c] <file.flo>
deflower --init <file> [bank <n>] [<part>] [at <address>] [c128]
deflower --dump <file> [<options>] <start>-<end> ..
deflower --dump <file.vsf> vic|colour
deflower --find <file> [<options>] <address or bytes> [in <start>-<end> ..]
deflower --info <file.vsf>
deflower --strings <file> [<options>] [<start>-<end> ..] [min <n>]
deflower --help
```

The `<file>` of `--init`, `--dump`, `--find` and `--strings` is a `.vsf`, `.prg`, `.bin` or `.crt`, with the options of a [`deflower` line](#deflower-file-bank-n-part-at-address) after it: `bank`, a part and `at`. A `.bin` needs `at`. A place is the part when a type or `at` follows it or it is in another bank (`$10000-$20000`), and for `--init` always; else it is the tool's own range.

All paths are file system paths. Numbers are decimal, or hex with a `$` prefix (quote it in the shell: `'$c000-$c100'`). A range's end is exclusive, as in a `.flo` file.

The exit code is 0 on success, 1 when a run has errors or doesn't verify (or `--init` finds a `.flo` file there already), and 2 for bad arguments or a missing file.

### Disassembling: `deflower <file.flo>`

Runs the `.flo` file: every `deflower` line in it is a run that loads a binary (and the files of its `load` lines), applies the annotations and traces the code. Each run writes into the `.flo` file's own output directory next to it, named after it: `game.flo` writes into `game_out/`. The directory is cleared first, so files of a renamed binary or a removed `export` don't stay behind; the output of other `.flo` files in the same directory is left alone, each in its own `<name>_out/`. An `out/` directory older versions wrote is left alone; delete it by hand. Inside it:
- `<binary>.asm`, the disassembly (see [The output](#the-output));
- `<binary>.map`, the memory map: one line per code run (split at routine labels, not at local `_` ones), per array and per gap, e.g. `$c007-$c009 word table`, per zero-page pointer no line declares (`$00fb-$00fd pointer`), and per array a loop indexes, as a suggestion (`$097e-$09f6 indexed by $3c60 with x $00-$77, 120 bytes`: x counted up from a constant to a `cpx` constant, or down to 0 with `bne` or `bpl`, and an indexed access inside; left out when one array other than a skeleton's `untouched_`/`unused_` range covers it already), and per auto label that starts a routine or names data, with what refers to it as the cross-references say it (`$c006 auto lC006 (called by: start)`): the spots nobody has named yet, while verify counts all of them. Branch and `jmp` targets inside a routine are left out. A range exported as source gets a line before what is in it: `$1000-$1592 export music.asm`;
- `<binary>.vs`, a VICE monitor label file: one `al C:c000 .start` line per label of the `.flo` files the output prints and per banked name it uses (not the auto labels or the `_` locals, which repeat); load it with `ll "game_out/game.vs"` in the monitor, or `x64sc -moncommands game_out/game.vs`;
- the exported files (`export`): binaries, and the `.asm` files of ranges exported as source, which `<binary>.asm` includes.

A run with errors (an area conflict, say) writes no `.asm`. Besides those, a run prints only warnings, errors, and the files it writes.

### Verifying: `--verify`

After writing each `.asm`, reassembles it, with the `.asm` files it includes, with Deflower's built-in assembler and compares every byte with the loaded binary:

```
Verify game_out/game.asm: 13 bytes emitted, 1 differ, 48 virtual, 1 gap
  code 9, text 0, typed data 4, plain bytes 0, auto labels 2
differ $c001 expected $07 got $08
gap $c00d-$c010 ; after rts at $c00c; 3 zeroes; no references
```

The second line breaks the loaded bytes that aren't virtual down into code, text (`screencode`, `ascii`), typed data and plain bytes (untyped ranges and `byte` ranges without a size, which only cover memory: the ones to look at next), and counts the auto labels (`lXXXX`, `dXXXX`, `aXXXX`). The first 10 differences are listed. A gap is loaded memory that no area covers; its range can be pasted into the `.flo` file. After the `;` comes what is known about it: the flow end or data right before it, a label on it, a fill of one value (`3 zeroes`, `13 times $ea`), what its bytes decode to as legal instructions from its start (up to a `jmp`, `rts` or `rti` in it, or filling it), and the instructions, `addr`/`rta` values and address setups that refer into it, an indexed operand just below it counting (`read by $c5ef (lda $c5fb, x)`), or `no references`. An included virtual area left out as unused still counts as covered. The exit code is 1 when anything differs or there is a gap.

### Watching: `--watch`

Does one run, then another whenever the `.flo` file, a `.flo` file it includes from disk, or a binary it loads changes, until interrupted with Ctrl-C, which finishes a run that has started and exits with 0. It waits for the files to settle, so an editor's save makes one run. A run with errors leaves all of the output directory as it was, so the last good output stays readable. Each run ends with a status line:

```
12:03:41 ok, watching game.flo
```

or `doesn't verify` (with `--verify`), or `failed, game_out/ unchanged`.

### C: `--c`

Also writes each run as C, for porting the program: `<binary>.c` next to its `.asm`, and `m6502.h`, which the C includes. Each instruction becomes a call of `m6502.h`'s, with the original as a comment after it: `lda_mem(table + 0x2 + x);  // lda table + $2, x`. The run prints `Writing game_out/game.c (N untranslated)`. The C builds with oscar64 and with gcc or clang.
- A routine, which starts at a label that isn't local (or at code nothing falls into), is a `void` function. The labels inside it are goto labels, and a jump to its own start is `goto m6502_start`.
- A routine also starts where a jump or branch from another routine goes, where a `jsr` goes, where an address in the data (`addr`, `rta`), an address setup or a loaded `jmp (pointer)` vector points, and after `ldx #imm` `txs`. A local label that starts one takes its scope's name in front (`entry_jump`), and one without a label is `routine_XXXX`, with a warning (`warning: $800d: the C starts a routine here, routine_800d; name it with a label`).
- `jsr` pushes the return address and calls the function (`jsr(0xc004); clear();`), and `rts` pops it and returns. A branch or `jmp` to another routine, or a fall into the next one, calls it and returns.
- A routine that returns past its caller (`pla` `pla` `rts`), or calls one that returns past more than one, is called with a check: `{ m6502_byte m6502_s = sp; jsr(0xc006); inner(); if (sp != m6502_s) return; }`.
- A jump to a computed address goes through `<binary>_goto(address)`, a switch over the routines' starts: a `jmp (pointer)` (`<binary>_goto(m6502_vector(vector))`, with the 6502's page wrap), an `rts` after the routine pushed an address, and a `jmp` or `jsr` whose operand the code writes. Another instruction whose operand the code writes reads it from memory when it runs (`a = MEM(0xc016);`, `inc_mem(m6502_word_at(0xc01a));`).
- An instruction whose flags nothing reads before they're set again, in this routine or after it returns, is plain C: `a = MEM(0xd012);`, `x++;`, `MEM(0x0400) = x;`. A `cmp` or `bit` then only keeps its read, `(void)MEM(0xd011);`, as it may be I/O, and a `clc`, `sec` or `clv` is only its comment. A store always is plain C. A routine that code the C doesn't see may call (a code entry, an interrupt, an address in the data) leaves all flags read at its `rts`.
- A banked name is a function the port writes (`chrout();`), and a `jsr` or `jmp` to memory the binary doesn't load calls `m6502_call(address)`, which the port writes too. A `jsr` pushes the return address first, as on the 6502 (`jsr(0xc005); chrout();`), so both end with `rts()` like generated code, and a banked name can be another binary's generated routine; a `jmp` to them pushes nothing.
- An interrupt handler is a function like the others: `m6502_interrupt(irq)` runs it as the 6502 would, and `rti` restores the flags and returns.
- The other labels are `#define`s of their addresses, renamed where they clash with C (to C23), its library or `m6502.h` (`int_`, `abort_`, `sec_`); a banked name too.
- The loaded memory that isn't virtual follows as arrays, with `<binary>_segments`; `m6502_load(<binary>_segments, <binary>_segment_count)` copies them into memory. A region the `.flo` file exports is an array of its own, read from its file: with oscar64's `#embed`, else from `<file>.h`, its bytes as C, which the run writes next to it (`charset.bin` gives `charset.h`).
- What the C can't express is `UNTRANSLATED(address, "<instruction>")`, which calls the port's `m6502_untranslated`: an instruction whose opcode the code writes, an unstable illegal opcode, `brk`, a `jsr` or jump into loaded memory that isn't code, and a fall into memory that isn't code. `<binary>_goto` calls it for an address without a routine.
- Hooks: a branch or `jmp` back, a tail call to a routine before it too, first runs `M6502_LOOP(address, cycles)`, with the cycles of the instructions from the target up to the jump, once each (for a tail call only the jump's own): a port can wait for a frame there, or count. A `txs` after `ldx #imm` (with only instructions that leave `x` alone in between, like `sei`) runs `M6502_RESET_STACK(address)` with the instruction after it, where a port can unwind the C stack (with `longjmp`) and call `<binary>_goto(address)`. Both are nothing unless the port defines them before including `m6502.h`.

Decimal mode is the NMOS 6502's; cycles aren't counted otherwise. Tail calls (a jump to another routine) only keep the C stack flat when the compiler makes them jumps, as oscar64 and gcc `-O2` do. Under oscar64, `MEM` is the C64's own memory, so the program's zero page and the compiler's share it, and a whole snapshot doesn't fit next to the compiled code: the port moves what it needs. Elsewhere `MEM` is a 64K array; define `MEM` before including `m6502.h` to hook I/O.

### Starting: `--init`

Takes a `.vsf` VICE snapshot, a `.prg`, a `.bin` or a `.crt` and writes a `.flo` skeleton next to it, `<file without extension>.flo`. It won't overwrite an existing `.flo` file. The skeleton holds:
- the facts, as `;` comments. For a snapshot: the banking (`$01`, and `$00` when it makes a banking line an input, which reads high), the CPU registers, the stack and the frames read from it (in an IRQ or NMI handler, the bytes it pushed so far, the KERNAL's and the interrupted PC; then each return address that follows a `jsr` in RAM, a guess), the IRQ/BRK/NMI vectors (and the hardware vectors while the KERNAL is banked out), each marked ROM, RAM or untouched RAM, changed KERNAL vectors, the video setup (VIC bank, mode, screen, character set or bitmap, sprites), the interrupt sources, the BASIC program and its `SYS`, and a patched CHRGET. For a `.prg` or `.bin`: the load range and the `SYS` of a BASIC stub. For a `.crt`: the hardware type and name, the banking its EXROM and GAME lines start with, the banks, the chips of the bank loaded and its load range, the cold and warm start of a `CBM80` header at `$8000`, and the hardware vectors when it loads `$fffa-$ffff`. The CPU, the video and the VIC interrupts are read from x64sc snapshots of VICE 3.x (`MAINCPU` 1.4 and `VIC-II` 1.3, renamed `MAINC64CPU` 1.5 and `VIC-IISC` 1.4 in 3.10); for others, a comment says which module isn't read or that there is none;
- for the C128: an x128 snapshot gives the MMU configuration instead of `$01`, the shared RAM, the C128's vectors and its BASIC program (from `$2d` and `$1210`), and the C128 includes. For bank 1 (`$10000-$20000`), the RAM vectors and the BASIC program are left out, as they are bank 0's, and the bank is read as all RAM. A `.prg` or `.bin` is a C128 program with `c128` last: its BASIC stub at `$1c01` and `include c128.flo`, without the BASIC ROM when the program loads over it. A `.prg` at `$1c01` without `c128` gets a comment saying so;
- the `deflower` line, with the options given;
- `code` lines for the entry points found (`snapshot_pc`, `interrupted`, `return_xxxx`, `irq`, `nmi`, `cold_start`, `reset`, ...), except those in ROM, the zero page, untouched memory or, for a `.crt`, memory it doesn't load;
- `untouched_xxxx` ranges from `$0400` up that still hold VICE's power-on pattern, and `unused_xxxx` ranges that hold only zeroes. Deflower warns when an instruction refers into one of them, as that range is in use after all;
- the includes that match the banking.

### Looking at the bytes: `--dump`

Prints the range as hex, 16 bytes a line from its start, then as PETSCII and as screen codes. Both text columns read the bytes with the lower/upper case character set and show every character that has a printable counterpart (letters, digits, punctuation, `£↑←`, reversed or not), graphics and control codes as `.`. Memory the file doesn't load shows as `..`.

For a snapshot, `--dump <file.vsf> vic` prints the VIC registers `$d000-$d02e` as last written (the rest are unused), one a line with its name and what it says: the mode, the sprites a bit register holds, the interrupt sources, the colour names, and the screen and charset or bitmap addresses `$d018` selects, absolute in the VIC bank CIA2 selects (`bank + $xxxx` without a `CIA2` module), as `--init` gives them:

```
$d011 $3b control 1: multicolor bitmap, display on, 25 rows, y scroll 3
$d012 $5f raster: line $05f
$d018 $1d memory: screen $4400, bitmap $6000
$d020 $00 border colour: black
```

`--dump <file.vsf> colour` prints the colour RAM (`$d800-$dbe7`): a line of 40 hex digits, the colour of each character, for each of the 25 screen rows. Both read the snapshot's VIC module (x64sc: `VIC-II` 1.3 of VICE 3.x, `VIC-IISC` 1.4 of 3.10) and fail for any other, naming the module and version found.

`--dump`, `--find` and `--strings` take any number of ranges, a blank line between the lines of two ranges. An argument may hold several, and a `gap` word in front of a range is skipped, as is a `;` and what follows it, so the `gap` lines of a verify report paste as they are, in quotes for the shell: `deflower --dump game.prg 'gap $5023-$5126 gap $5b2f-$5b38'`.

### Searching: `--find`

Searches the file's memory, or the ranges after `in`, and prints each hit's address, kind, and the 8 bytes from there.
- One number above 255, or one hex number of 3 or 4 digits, is an address. It is found as a word (`addr`), as the address minus one (`rta`, an `rts` dispatch table), and as a low and a high byte at the same index in two tables 2 to 256 bytes apart (`lo/hi`).
- Anything else is a byte sequence, in one argument or several: `--find game.prg '$a9 $00 $8d'` or `--find game.prg '$a9' '$00' '$8d'`.

### A snapshot's state: `--info`

Sums up a VICE snapshot without writing a `.flo` file: the machine, the snapshot format and the VICE that wrote it (unknown for a format 1.x one), the CPU registers with the flags (`NV-BDIZC`, a set one in capitals), the processor port and what it banks in, the cartridge lines, the VIC (bank, mode, screen and charset or bitmap, colours, sprites, interrupts; the registers one by one are `--dump <file.vsf> vic`), the CIA ports and interrupt sources, and the modules read and not read, with their versions:

```
3dgolf_snap.vsf: VICE snapshot of a C64SC, format 2.0, VICE 3.9.0 r45460
CPU: PC $2ef7 A $37 X $ff Y $00 SP $f8 P $20 nv-bdizc
memory: $00 = $2f, $01 = $06: BASIC out, KERNAL in, I/O in; EXROM 0, GAME 0
VIC: bank 1 ($4000-$7fff), multicolor bitmap, screen $4400, bitmap $6000, display on, border light grey, background white, sprites on: 0, 1, 2, 3, 4, 5, 6, 7, interrupts: raster at line $05f
CIA1: port A $7f (direction $ff), port B $00 (direction $00), IRQ sources: timer A
CIA2: port A $96 (direction $3f), port B $00 (direction $00), NMI sources: none
read: MAINCPU 1.4, C64MEM 0.1, CIA1 2.5, CIA2 2.5, VIC-II 1.3
not read: C64CART 0.1, SID 1.5, ...
```

### Finding text: `--strings`

Lists the stretches that read as PETSCII (`ascii`) or screen codes (`screencode`): at least 6 characters besides spaces (or `min <n>`), at least half of them letters and half of them different (or 10 different), the letters in one case apart from a capital starting a word, and letters that read like words: enough vowels, a vowel in each word but a short abbreviation, no punctuation inside a word but `'-.,/:`, no four vowels or unlikely consonants in a row, no `q` without a `u`, and no short run of letters repeated, which tables of small numbers (screen codes `$01`-`$1a` are letters) break. Three spaces end a text, so a padded screen line gives its texts one by one. Each prints as a line to paste into the `.flo` file, then the text:
- `$c100 ascii[until $00]` when it ends in `$00` or `$ff`;
- `$c100 ascii[lengthbyte]` when its length comes before it;
- `$c100-$c10c ascii` otherwise.

These are only candidates.

## Running the code: `flower`

```
flower <file> [--bank <n>] [--at <address>] [--from <offset>] [--size <n>]
              [--run <address>] [--until <address> ..] [--limit <n>] [-o <file.bin>]
flower --help
```

Flower runs a program's code and writes the 64K memory after the run as a `.bin`, for Deflower to disassemble with `deflower <dump>.bin at $0000`: a packed program unpacked, code copied to where it runs, tables the program builds at the start. It is a separate command, the second executable of this package, on mpu6502's 6502 emulator.

- The `<file>` is a `.prg`, `.bin`, `.crt` or `.vsf`, with the options of a [`deflower` line](#deflower-file-bank-n-part-at-address) as flags: `--bank` and `--at`, and `--from` and `--size` for the part, its start (a `.prg`'s address, a `.bin`'s or a bank's offset) and its number of bytes. A dump loads with `--at 0`, so one run's output is the next run's input: run a program in stages.
- `--run <address>`: where to start. By default a snapshot's PC, or else the SYS in the first BASIC line at the load address, which starts as BASIC's `SYS` does, with the return to BASIC on the stack. A `.vsf` also gives the registers, the processor port and the VIC registers.
- `--until <address>`: stop when the PC gets here, after at least one instruction (so `--until` may be the start). May be given more than once.
- `--limit <n>`: stop after this many instructions, 100000000 by default.
- `-o <file.bin>`: the dump, `<file without extension>_run.bin` next to the file by default.

The machine is a C64 without ROM images, deterministic, so a run always gives the same dump:

- 64K of RAM, banked by the processor port at `$00`/`$01`: BASIC, KERNAL, character ROM and I/O where the C64 has them. Writes go to the RAM under a ROM.
- A jump or `jsr` into a banked-in BASIC or KERNAL ROM returns at once, as an `rts`, and is listed as a ROM call. Reading a banked-in ROM reads the RAM under it, and is listed.
- I/O reads give what was last written there, except `$d011`/`$d012`, a raster line that follows the cycles (63 a line, 312 lines), and `$dc01`, which gives `$ff`: no key pressed. There are no interrupts.
- The run stops at `--until`, at the instruction limit, when the program returns to BASIC, at a jam or an unstable illegal opcode (XAA, LAX #, AHX, TAS, SHX, SHY), or at a `brk` with the KERNAL banked in.

It prints a report, `--init`-style comments, then the dump it writes:

```
; Ran 394392 instructions, 1279759 cycles, from $080d
; Stopped at $080d: reached --until
; CPU: PC $080d A $00 X $00 Y $11 SP $f6 P $23
; Banking: $01 = $37 (BASIC, I/O, KERNAL)
; Executed: $0100-$012b, $0130-$01a3, $080d-$081c, $1829-$1865
; Written: $009f-$00a0, $00a7-$00a8, $00ae-$00b0, $00fd-$01f9, $0334-$03d0, $07e7-$316f
; ROM called: none
; ROM read: none
; I/O read: none
; I/O written: colour RAM $dbe7-$dbe8
Writing upic_run.bin, for: deflower upic_run.bin at $0000
```

The ranges are end exclusive; the I/O lines list each register with how often it was read or written, colour RAM as ranges. At the instruction limit the report also says where the last 256 instructions ran and the I/O registers they read: code waiting for a key, a joystick or an interrupt never gets further on this machine (`The last instructions ran in $5851-$585c, reading $dc01`). That is where a VICE snapshot is still the answer.

The exit code is 0 when the run reached `--until`, or without `--until` stopped at the limit or returned to BASIC; 1 when it stopped any other way (the dump is written anyway); 2 for bad arguments or a missing file.

## The .flo format

A `.flo` file says how to disassemble one or more binaries. One statement per line; blank lines and indentation are ignored. A line that doesn't fit the format stops the whole file: `Failed to parse <file>:`, then one `line N: expected <parts>, found <token>` per bad line.

```
; The game, loaded at $0801.
deflower game.prg
include c64.flo

$0810 code start
$0900 code irq
$d020 virtual byte border_color
$1000 screencode[20] title_text
$1014-$1020 addr level_table
$2c75 code print_inline (ascii[until $ff] text)
```

### `deflower <file> [bank <n>] [<part>] [at <address>]`

Starts a run: loads a file (see [File names](#file-names)). The lines after it, up to the next `deflower` line, annotate that binary, and its output is `<file without extension>.asm` in the output directory, from the last part of its path: `deflower original/game.prg` in `game.flo` writes `game_out/game.asm`. It must come before any annotation line. Two runs in one `.flo` file that would write the same `.asm`, like two runs of one binary, are an error: give each run a `.flo` file of its own. The file is one of:
- a `.vsf` VICE snapshot: its 64K of RAM; of an x128 snapshot, RAM bank 0;
- a `.prg`: a 2-byte load address, then the bytes. `at` loads them at another address;
- a `.bin`: only the bytes, loaded at the `at` address, which it needs: `deflower kernal.bin at $e000`;
- a `.crt` cartridge image, of any hardware type (normal, Ocean, Magic Desk, EasyFlash, ...): one bank of it, `bank 0` unless `bank` says otherwise. The bank's chips (its `CHIP` packets) are joined by load address into one block, which loads at its first chip's address, or `at`. A part of the block, by offsets, loads at the address its first byte's chip gives it: with an EasyFlash bank 1 of a ROML chip at `$8000` and a ROMH chip at `$a000`, `deflower game.crt bank 1` loads `$8000-$bfff`, and `deflower game.crt bank 1 $2000-$4000 at $e000` loads the ROMH chip at `$e000`, as it shows in ultimax mode. A part that runs across chips that don't join up, like a ROML at `$8000` and a ROMH at `$e000`, is an error: pick one chip with a part. Deflower doesn't follow the bank switching; load each bank in a run of its own, or the ones that show together with `load` lines.

The part picks some of a `.prg`, `.bin` or `.crt` bank: the start of an annotation line, a place and a type, here for a `.prg`'s addresses or a `.bin`'s or bank's offsets. A range takes those bytes, a type with a size that many elements, and a place without either runs to the end of the file. The part loads where it is, or at `at`:

```
deflower cartridge.bin $50 byte[$2000] at $8000
deflower game.prg $378b-$3801 at $0111
deflower stub.bin $3 at $0801
```

A snapshot's part is in 24-bit addresses, the bank above the low 16 bits, as the C128's monitor writes them: `$10400` is `$0400` in bank 1. `deflower tws.vsf $10000-$20000` loads an x128 snapshot's RAM bank 1 as the CPU sees it, with the RAM the banks share (as the MMU's RAM configuration register, `$d506`, sets it) from bank 0; a smaller range loads that piece of the bank. A C64 snapshot has bank 0 only. The run's annotations still use 16-bit addresses.

A part sized by `code`, `until` or `lengthbyte`, or by both an end and a size, or a snapshot's part across banks, is an error.

A file that runs past `$ffff` is an error.

Runs in the same `.flo` file are independent, but they share labels: a run gets the labels the others give (with their own lines, not from an include) to memory they load and it doesn't. A loader's `jmp $1c52` then prints the main part's `start`, without a warning. They are weak, like included labels: printed as a define only when used, and none where the run has a label of its own there, where the other runs disagree, or where the run uses the name elsewhere.

### `load <file> [bank <n>] [<part>] [at <address>]`

Loads one more `.prg`, `.bin` or `.crt` bank into the run, with the options of the `deflower` line, e.g. a program's second part or the overlay it loads at run time:

```
deflower game.prg
load levels.prg
load music.bin at $1000
```

or a cartridge's other bank where it banks in:

```
deflower game.crt bank 0
load game.crt bank 5 $2000-$4000
```

It also puts code where it runs, when the program copies it there first: the stack page, the tape buffer, under a ROM. Load that part of the `.prg` again at the address the code runs at, and the code is traced there, in the same output, with the calls to it resolved:

```
deflower game.prg
load game.prg $378b-$3801 at $0111
$0111 code move_up
```

The bytes at their load address stay as they are, data or a gap.

The files load in order, the `deflower` line's first, and a later one wins where they overlap, without a warning: a part can patch another, or a snapshot. The run's output is still the one `.asm`, with each part under its own `*=` origin. A `load` line comes after a `deflower` line and only in the `.flo` file itself, not in an included one or in a block.

The words `load`, `bank` and `at` are only keywords on a `deflower` or `load` line: elsewhere they can be labels, like the KERNAL's `load`.

### `include <file>`

Reads the lines of another `.flo` file into the current run, e.g. a machine's I/O registers and ROM routines. The file is looked up relative to the including file (see [File names](#file-names)); when there is none and its name is a plain one, a file built into Deflower is used:
- `c64.flo`: all of the C64 pieces below, the view with `$01 = $37`;
- `c64_zeropage.flo`;
- `c64_system.flo`: `$0100-$0800`, the stack, KERNAL workspace and vectors, the screen;
- `c64_io.flo`;
- `c64_basic.flo`: the BASIC ROM at `$a000-$bfff`, its entry points from `c64_basic_names.flo` and the ROM itself, a virtual range that hides the RAM under it;
- `c64_kernal.flo`: the KERNAL ROM at `$e000-$ffff`, likewise with `c64_kernal_names.flo`;
- `c64_basic_names.flo` and `c64_kernal_names.flo`: only the entry points, as `banked` lines, for a program that runs with the ROM banked out and its own code under it, but banks the ROM back in to call it. `--init` includes them for a snapshot with the ROM banked out;
- `c128.flo`: all of the C128 pieces below, bank 0 with the MMU configuration `$00`;
- `c128_zeropage.flo`;
- `c128_system.flo`: `$0100-$1300`, the stack, the KERNAL's RAM routines (`fetch`, `stash`, `cmpare`, `jsrfar_ram`, `jmpfar_ram`), vectors, the 40 column screen, BASIC's stack, the function keys;
- `c128_io.flo`: the VIC-IIe, SID, MMU (`$d500` and `$ff00-$ff04`), VDC and CIAs;
- `c128_basic.flo`: BASIC 7.0 at `$4000-$bfff`, its math jump table at `$af00` and the monitor;
- `c128_kernal.flo`: the screen editor's jump table at `$c000`, the KERNAL's at `$ff47-$fff5`, the interrupt entries at `$ff05`/`$ff17`.

The routines called with data after the `jsr`, like `primm`, are `banked` lines without a parameter list: give the program's calls a `code` line with one where the data matters.

Included files may include others, but can't contain `deflower` lines.

### File names

The file of a `deflower`, `load` or `include` line is a path, relative to the directory of the `.flo` file the line is in, or absolute: `game.prg`, `original/game.prg`, `../shared/labels.flo`, `/home/me/c64/game.vsf`. Unquoted it is letters, digits and `.`, `_`, `?`, and with a `.` or `/` in it also `-`, `+` and `~`: `vice-snapshot-20261105081036.vsf`; `~` is not the home directory. Other characters, like spaces, brackets and commas, need the quotes. In double quotes it may hold any character but a quote: `"my game (1984).vsf"`, `"snapshots/level 2.vsf"`. The file of an `export` is a name without a `/`, as it goes into the output directory: `export sprites-1.bin`.

A VICE snapshot holds the RAM only, not the ROMs or the I/O banked over it, so without these lines a jump into the KERNAL traces the RAM underneath. Include the pieces the program has banked in. A code line of the file's own inside an included virtual area, like code under the KERNAL with `c64_kernal.flo` included, is a warning, and isn't traced: include the `_names` file instead.

Included lines are weak: any line of the including file that covers the same memory or names the same address wins, whatever the order, and an included element it overlaps is dropped. The rest of that included line loses its name and comment: it still covers its memory, but operands there print a plain address. Between two included lines, the later one wins in the same way: its name, comment and elements replace the earlier line's where they overlap, and the rest of the earlier line loses its name. Included areas still stop the code tracing. Included virtual areas and included labels on memory no area covers are only printed when an instruction's operand or an `.addr` value refers to them. The label and comment of an included `code` line always print, on the code it names, like those of an included data line that isn't virtual, and of an included label on the first byte of traced code. An included `code` line on a data line of the including file's own is dropped without a warning; on data an included line declares, or found by the tracing, it still warns that the code entry is data.

Putting `code` lines in a file other `.flo` files include is bad design. A `code` line says two things: the name of an address, and that the bytes there are code, to be traced. The second is only true for the binary the file describes, and a file included for its names is shared with runs of other binaries, which may hold something else at the address. Keep the names an included file shares to single-address labels and `banked` lines, as the built-in `_names` files do, and the `code` lines in the `.flo` file of the binary they describe, or in a file only it includes.

### `; text` or `# text`

A comment, on a line of its own or after the last part of any line. On a line of its own it is printed above the next annotation line's address in the output; consecutive comment lines stay together. After an annotation line it belongs to that line, printed after the comment lines above it: `$c000 code start ; entry point`. After a `{` line it goes onto the base address, as one above it does; two lines on one address keep both their comments. After a `deflower`, `load`, `include` or `}` line it is only a note in the `.flo` file.

### Annotation lines

```
<address or range> [virtual] [<type>[<size>]] [<label>] [(<parameters>)] [noreturn] [export <file>] [{]
```

The parts come in exactly this order, each at most once:

- **address**: `$hex` (either case) or decimal, e.g. `$c000`, `49152`.
  **range**: `start-end`, with the end EXCLUSIVE (`$c006-$c008` is two bytes). A range sets the element count to whatever fits; a `[size]` on the same line is ignored. A line whose elements run past `$ffff` is an error.
- **virtual**: memory the program uses but doesn't contain (I/O, zero page, screen). Output as a `.virtual` reservation, not as data. A data element on memory the binary doesn't load is made virtual anyway, with a warning, so it isn't printed as zero bytes.
- **type**:
  - `screencode` or `ascii`: text. It prints as `.text`: `screencode` in Commodore screen codes (64tass's `"screen"` encoding), `ascii` in Commodore ASCII (64tass's `"none"`); as `.null` when sized by `[until $00]` and as `.ptext`, on one line, when sized by `[lengthbyte]`.
  - `byte`, `word`, `long` (24 bits), `dword`.
  - `addr`: a 16-bit address, printed as `.addr` with the label of the address it holds. Code that stores both halves of a constant address into an `addr` (four instructions in a row: an immediate load and a store per half) labels that address, even in a gap, and prints the loads as `#<label` and `#>label`. A zero-page pair that code uses through `(zp), y` or `(zp, x)` counts as an `addr` without a line, unless a line of the file's own types either byte otherwise; the map lists these pointers.
  - `rta`: a 16-bit address minus one, as an `rts` dispatch table holds it: printed as `.rta` with the label of the address plus one, which is traced as code.
  - `sbyte`, `sword`, `slong`, `sdword`: signed numbers, printed as `.char`, `.sint`, `.lint` and `.dint`, e.g. `.char -3`.
  - `code`: an entry point to trace from; any `[size]` is ignored.

  A range without a type is a placeholder: printed as bytes, but a later, more specific line may narrow part of it without a conflict. A single address without a type only names (or comments) that address and covers no memory, so it can sit inside another line's array or word, e.g. a high score on the screen. Inside an array, a word or an instruction, a label is printed as `label = $addr` after it.
- **size**:
  - `[n]`, the element count, e.g. `byte[8]`. `n` is a number, or `*` and `+` over numbers (`*` binds tighter, no parentheses): `byte[$af]`, `byte[40*21]`, `byte[40*19+5]`. A count of 0 (or a range too short for one element) is an error.
  - `[until n]`: the elements up to and including the first one that holds `n`, e.g. `ascii[until $00]` for a null-terminated string. No such element before memory the binary doesn't load is an error; on an included line it only names the address, as the line may describe a binary the run doesn't load.
  - `[lengthbyte]`, only for one-byte types: a byte holding the number of elements after it, then those elements, e.g. `ascii[lengthbyte]` for a `.ptext` string. A length byte the binary doesn't load, or elements it doesn't load all of (unless `virtual`), is an error, again only a name on an included line.
- **label**: a name for the address, from `[A-Za-z0-9._?]`. It can't be a reserved word: `deflower`, `include`, `virtual`, `banked`, `refers`, `export`, `screencode`, `ascii`, `byte`, `word`, `long`, `dword`, `addr`, `rta`, `sbyte`, `sword`, `slong`, `sdword`, `code`, `until`, `lengthbyte`, `noreturn`.

  A label starting with `_` is local to its routine, e.g. `$acb6 _attr_loop`, and prints as a 64tass cheap local label: the cross-references name its referrers by the routine, not by it, the map doesn't split there, and another routine can use the same name. 64tass only sees it from the last label before it that doesn't start with `_` up to the next one, an automatic `lXXXX` too; an operand from outside that is an error, as is one local name twice in it.
- **(parameters)**, only on a code line: the data that follows every `jsr` to this address in memory, which the routine reads and steps over, as a comma-separated list of `<type>[<size>] [<name>]`, e.g. `$2c75 code print_inline (ascii[until $ff] text)`. At each call site the data is registered, the names are printed after the `jsr`, and the tracing carries on after the data. A data line at a call site wins over the list for that call; the tracing then carries on after that line's data.
- **noreturn**, only on a code line: a `jsr` to this address doesn't return, so nothing after the call (or after its parameters) is traced.
- **export `<file>.bin`** or **export `<file>.prg`**: writes the memory the line covers to `<file>.bin` in the output directory, or to `<file>.prg` after a 2-byte load address (the region's start), and puts `.binary "<file>.bin"` (or `.binary "<file>.prg", 2`, skipping the load address) there in the output instead of the data. Only for a data line (a range or a type, not code, not virtual) of the `.flo` file itself, not an included one; each file name once per `.flo` file. The region is fixed data: the code tracing stops at it, even without a type, and labels inside it are printed as `label = $addr` after it.
- **export `<file>.asm`**: disassembles the range into `<file>.asm` in the output directory and puts `.include "<file>.asm"` there in the output instead, for a part like a music player in a file of its own. 64tass reads an included file as if it stood there, so the labels work across both files, and the two assemble to the same bytes as one file. Only for a range without a type of the `.flo` file itself: `$1000-$1592 music export music.asm`. The range covers no memory of its own: the code in it is traced and the other lines say what it holds, as without the `export`, and a label or comment on the line names its start. A binary may be exported inside it, but another `.asm` range may not overlap it. An edge of the range that cuts an instruction, an element, an array or an exported binary in two is an error. The file's name can't be that of a run's `.asm`.
- **{**: opens a block, see [Blocks](#blocks).

Two lines may only cover the same memory if the earlier one is a placeholder (or both say exactly the same); otherwise it's an area conflict, and that run's output isn't written.

### `<address> banked <label>`

A `jsr`, `jmp` or branch target in memory banked in over the binary's RAM when the program goes there, like a KERNAL routine while the RAM under the KERNAL holds the program's data. A jump or call to the address prints the label, and the tracing doesn't follow it; so does an `rta` value. An `.addr` value and an address setup's `#<`, `#>` print it when the RAM has no label on the address itself. The RAM at the address keeps its own lines: a read or write of it prints the RAM's name. A label with the same name at the same address names the same routine: an included one gives way to the other. The KERNAL and BASIC entry points of `c64.flo` are banked lines.

It also names a routine that only exists at run time, outside the binary and not in ROM: RAM code a KERNAL or loader installs before the program runs, called where the binary doesn't load (`$0250 banked lda_bank1_fb`). The call then doesn't warn.

The label is printed as `label = $addr` at the top of the output, with the line's comment and who calls or jumps to it; an included one only when something does. Takes nothing else: no range, type or `virtual`.

A code line of the file itself at the same address wins over an included banked line, and is an error next to one of its own.

```
$ea31 banked kernal_irq
```

### `<address> refers <label>`

Names the operand of one instruction, the one at the address, where the name the output would pick there is the wrong one for it: a pointer to the start of a block that an included file labels as a jump slot, say. Every other use of the address keeps its name. The label is one of the `.flo` file's or a banked name, printed plus or minus the distance to the operand's address (`lda table + $1`), or else a name of its own for the operand's address, printed as a define at the top of the file (`copy_start = $c100`).

On an immediate of an address setup (an immediate `lda`, `ldx` or `ldy` of each half of a constant address and its store into an `addr`, see `addr` above) it names both of them: `lda #<copy_start` and `lda #>copy_start`. A label must then be on the built address itself, since `<label + 1` reads differently in different assemblers.

```
$c000 refers copy_start
```

It also names the operand of self-modifying code: an instruction whose operand bytes another instruction writes or modifies (a branch aside). Such an operand otherwise prints as a number, since it is only what the binary holds, with a comment saying who sets it, and names nothing. With the line it prints the label, plus or minus the distance to the value the binary holds there: `lda voice_1_notes + $1000, y` for `$c1db refers voice_1_notes`. The name must be a label then: a name of its own would only name what the binary happens to hold. A self-modified immediate, which isn't an address, is named by a plain label on its operand byte instead: `$c33f receive_raster_compare` for `$c33e sbc #$32` prints `receive_raster_compare = * + 1` above the `sbc`, and the stores to `$c33f` use the name.

A line on anything but an instruction with an address operand or an address setup's immediate is an error, as is a name of its own given two addresses. Takes nothing else: no range, type or `virtual`.

### Blocks

```
<address> [virtual] {
    ...
}
```

A block: every address inside it, up to the `}` on its own line, is an offset from the opening line's address, e.g. a chip's registers from its base. `virtual` on the opening line makes every line inside virtual. The opening line takes nothing else (no range, type or label) and covers no memory; a comment above it goes onto the base address. Blocks don't nest, and a block must be closed before the next `deflower` line or the end of the file.

```
$d400 virtual {
    $00 word freq1
    $04 byte control1
}
```

### The grammar

The syntax in full, as `src/flo/flo.ldb` has it (ANTLR 4 notation: `?` optional, `*` any number, `|` or, `name=` names a part, `# name` names an alternative; the upper case rules are the words).

```antlr
grammar Flo;

file        : statement* EOF ;

// One statement per line. A comment on a line of its own attaches to the
// next annotation line, one after an annotation to that line.
statement   : COMMENT? NL                                    # blank
            | 'deflower' image COMMENT? NL                   # deflower
            | 'load' image COMMENT? NL                       # load
            | 'include' file=fileName COMMENT? NL            # include
            | '}' COMMENT? NL                                # endBlock
            | annotation COMMENT? NL                         # line
            ;

// A file to load into memory: a .vsf as a whole, a .prg at its own address
// unless 'at' says otherwise, a .bin at the 'at' address, a .crt bank at its
// chips' address unless 'at' says otherwise. A place picks a part: a .prg's
// addresses, a .bin's offsets; a type sizes it like a data line, and without
// an end or a type the part runs to the end of the file.
image       : file=fileName ('bank' bank=number)? (part=place size=dataType?)?
              ('at' address=number)? ;

// A file name, a path relative to the .flo file or an absolute one; in
// quotes it may hold any character but a quote.
fileName    : ID | FILE | PATH | STRING ;
// An export file goes into the output directory, so it has no directory.
exportName  : ID | FILE ;

annotation  : at=place 'virtual'? 'banked'? 'refers'? type=dataType? label=name?
              parameters? 'noreturn'? ('export' exportFile=exportName)? '{'? ;

// The words of the 'load' line are only keywords there.
name        : ID | 'load' | 'bank' | 'at' ;

// A range's end is exclusive.
place       : start=number ('-' end=number)? ;
number      : INT | HEX ;

dataType    : typeName ('[' size? ']')? ;
typeName    : 'screencode' | 'ascii' | 'byte' | 'word' | 'long' | 'dword'
            | 'addr' | 'rta' | 'sbyte' | 'sword' | 'slong' | 'sdword' | 'code' ;
// '*' binds tighter than '+'.
size        : 'until' terminator=number                      # until
            | 'lengthbyte'                                   # lengthByte
            | number (op=('*' | '+') number)*                # count
            ;

// The data after each jsr to a code line's address.
parameters  : '(' parameter (',' parameter)* ')' ;
parameter   : dataType label=name? ;

HEX     : '$' [0-9a-fA-F]+ ;
INT     : [0-9]+ ;
ID      : [A-Za-z0-9._?]+ ;
// A name with a '.' that ID can't hold, like vice-snapshot-1.vsf; with no
// '.' it would take a decimal range like 10-20.
FILE    : [A-Za-z0-9._?~+-]* '.' [A-Za-z0-9._?~+-]* ;
PATH    : [A-Za-z0-9._?~+-]* '/' [A-Za-z0-9._?~/+-]* ;
STRING  : '"' ~["\r\n]* '"' ;
COMMENT : [;#] ~[\r\n]* ;
NL      : [\r\n]+ ;
WS      : [ \t]+ -> skip ;
```

## The output

`<name>_out/<binary>.asm` is 64tass source, all lowercase except labels and comments:
- code, with operands printed as labels where there is one (`label + $offset` inside an array). Targets without a `.flo` label get an automatic one: `lXXXX` for code, `dXXXX` for data, `aXXXX` for other addresses;
- the data, as `.byte`, `.word`, `.long`, `.dword`, `.addr`, `.rta`, `.char`, `.sint`, `.lint`, `.dint`, `.text`, `.null`, `.ptext` and `.binary`, and the placeholders and `byte` ranges without a size as `.byte`, a run of 16 or more equal bytes there as `.fill 61, $ff` (up to a label, a comment or the range's end). Loaded memory no line or trace claims (a gap) isn't printed: a `*=` follows it;
- `.virtual` blocks for the virtual areas;
- `*=` at every jump in the addresses;
- `.include "<file>.asm"` for a range exported as source, whose file holds its disassembly;
- labels on memory that isn't loaded or inside an array as `label = $addr` defines, and labels on an instruction's operand bytes as `label = * + 1` above the instruction;
- above each label, the instructions that refer to it, named by the routine they are in: `; called by:`, `jumped to by:`, `read by:`, `written by:`, `modified by:`;
- self-modified operands as numbers with `; operand set by <routine>`, unless a `refers` line names them;
- an operand a `refers` line names with that name, and its name of its own as a define at the top;
- an illegal opcode that has the mnemonic and addressing mode of another one, which an assembler picks instead (the legal one, else the lowest), as its bytes with the instruction in a comment: `.byte $eb, $01 ; sbc #$01`. These are `$eb` (`sbc #`), `$2b` (`anc #`) and the extra `nop`s.

Illegal opcodes need 64tass's `-i` (`--6502`) option: `64tass -i -o game.prg game_out/game.asm`.

A branch the instruction right before it decides is traced one way only: after `lda`, `ldx` or `ldy #<value>`, a `beq`, `bne`, `bmi` or `bpl` that the value always takes ends the flow like a `jmp` (`lda #$00` / `beq`, a short jump), and one it never takes isn't followed (its target keeps a label); the second of two branches in a row on the same flag with opposite conditions (`bne` / `beq`, `bcc` / `bcs`, `bpl` / `bmi`, `bvc` / `bvs`) is always taken. The bytes after an always taken branch aren't traced, so data there makes no warning, and the output has a blank line after it, as after a `jmp`. The other way is traced after all when another flow reaches the branch itself or when code writes the load's operand.

A flow into the operand bytes of a `bit` that decode to an instruction ending where the `bit` ends, a BIT skip's hidden entry (`lda #$02` / `.byte $2c` / `lda #$03`), keeps both, whichever is traced first: the outer instruction prints, `bit $03a9`, the hidden one only as its label, `two = * + 1` above it, and the tracing carries on from both.

The warnings point at suspect spots without stopping the output, as `warning: $addr: text`: a flow into data, into the middle of an instruction or into memory the binary doesn't load, a `jsr` that returns into data, an instruction that runs into another area or past the end of the binary, a jam (these three name the code line their flow started from, to find a wrong one), a `jsr`, `jmp`, `rta` or code line whose flow reaches a `brk`, or a second illegal opcode, within 8 instructions, as a guessed entry into graphics does (`warning: $c7fb: jsr $3013 (l3013) reaches a second illegal opcode, slo, at $3018 after 2 instructions: data?`; one illegal opcode alone is no sign), a `jmp ($xxff)`, which reads its high byte from `$xx00` as the 6502 does (both pointer bytes become `.byte`s where the binary loads them, the high one with a comment naming the pointer), a data line on memory the binary doesn't load, a code line inside an included virtual area, an operand that refers into an `untouched_` or `unused_` range of the skeleton, and with `--c` a routine the C starts where there's no label.
