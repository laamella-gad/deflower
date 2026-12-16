# Deflower

Deflower semi-automatically disassembles 6502 binaries, made for the Commodore 64. It traces the code by itself, following the control flow from the entry points you give it. You supply the rest: labels, comments, and what the data is (text, bytes, words, address tables, more code entries). Those annotations live in a `.flo` file, and the work is a loop: run Deflower, read the output, annotate, run again. The output is an assembly file for [64tass](https://tass64.sourceforge.net/) that assembles back to the same bytes.

## Building

Each release has ready-made executables for Linux and Windows (x86-64): `deflower-linux-x86_64.tar.gz` and `deflower-windows-x86_64.zip`. The Windows one needs Windows 10 (version 1903) or later.

Deflower is written in [Turbo Pasthon](https://github.com/matozoid/turbo_pasthon) and needs nothing else. `PST` names the compiler; by default `pst` on the path, else `../turbo_pasthon/build/pst`.

- `pst release Deflower.pst -o bin/deflower` writes the executable; `--target windows -o bin/deflower.exe` the Windows one.
- The `./deflower` script runs it from anywhere, and rebuilds it first when it is missing or a source is newer.
- `pst test . -r` runs the unit tests, and `pst run tests/SnippetTests.pst` the snippet tests, on a built `bin/deflower`.
- `tools/flo.sh` regenerates the `.flo` parser from its grammar, `src/flo/flo.ldb`, with [Lindeboom](../lindeboom)'s Pasthon version (its sources in `LINDEBOOM_SRC`, else next to this project). The generated parser and Lindeboom's runtime are committed in `src/flo/`, so building needs no Lindeboom; a test fails when they are out of date with the grammar.
- `src/help.txt` and the built-in `.flo` files of `src/includes/` are compiled in (`src/BuiltIns.pst`).

## Getting started

1. `./deflower --init game.prg` (or a VICE snapshot, `game.vsf`) writes `game.flo` next to it: a skeleton with what can be read from the file, as comments, then the `deflower` line, `code` lines for the entry points it found, and the matching includes.
2. `./deflower --watch --verify game.flo` runs the disassembly, writes `out/game.asm`, and runs it again whenever you save `game.flo`.
3. Read `out/game.asm`, the warnings and the verify report. Add labels, comments, data types and code entries to `game.flo`, and save.

A disassembly reassembles to the original bytes when it verifies with 0 differ, and is complete when it also has 0 gaps: every loaded byte is code or declared data. That isn't the end, though: the goal is to understand the program, so name its routines and variables, type its data and explain what it does.

## The command line

```
deflower [--verify] [--watch] <file.flo>
deflower --init <file> [<part>] [at <address>] [c128]
deflower --dump <file> [<options>] <start>-<end>
deflower --dump <file.vsf> vic|colour
deflower --find <file> [<options>] <address or bytes> [in <start>-<end>]
deflower --strings <file> [<options>] [<start>-<end>] [min <n>]
deflower --help
```

The `<file>` of `--init`, `--dump`, `--find` and `--strings` is a `.vsf`, `.prg` or `.bin`, with the options of a [`deflower` line](#deflower-file-part-at-address) after it: a part and `at`. A `.bin` needs `at`. A place is the part when a type or `at` follows it or it is in another bank (`$10000-$20000`), and for `--init` always; else it is the tool's own range.

All paths are file system paths. Numbers are decimal, or hex with a `$` prefix (quote it in the shell: `'$c000-$c100'`). A range's end is exclusive, as in a `.flo` file.

The exit code is 0 on success, 1 when a run has errors or doesn't verify (or `--init` finds a `.flo` file there already), and 2 for bad arguments or a missing file.

### Disassembling: `deflower <file.flo>`

Runs the `.flo` file: every `deflower` line in it is a run that loads a binary (and the files of its `load` lines), applies the annotations and traces the code. Each run writes into `out/` next to the `.flo` file, which is cleared first:
- `out/<binary>.asm`, the disassembly (see [The output](#the-output));
- `out/<binary>.map`, the memory map: one line per code run (split at routine labels), per array and per gap, e.g. `$c007-$c009 word table`;
- the exported binaries (`export` on a data line).

A run with errors (an area conflict, say) writes no `.asm`. Besides those, a run prints only warnings, errors, and the files it writes.

### Verifying: `--verify`

After writing each `.asm`, reassembles it with Deflower's built-in assembler and compares every byte with the loaded binary:

```
Verify out/game.asm: 13 bytes emitted, 1 differ, 48 virtual, 1 gap
differ $c001 expected $07 got $08
gap $c00d-$c010
```

The first 10 differences are listed. A gap is loaded memory that no area covers; the `gap` lines can be pasted into the `.flo` file. An included virtual area left out as unused still counts as covered. The exit code is 1 when anything differs or there is a gap.

### Watching: `--watch`

Does one run, then another whenever the `.flo` file, a `.flo` file it includes from disk, or a binary it loads changes, until interrupted with Ctrl-C, which finishes a run that has started and exits with 0. It waits for the files to settle, so an editor's save makes one run. A run with errors leaves all of `out/` as it was, so the last good output stays readable. Each run ends with a status line:

```
12:03:41 ok, watching game.flo
```

or `doesn't verify` (with `--verify`), or `failed, out/ unchanged`.

### Starting: `--init`

Takes a `.vsf` VICE snapshot, a `.prg` or a `.bin` and writes a `.flo` skeleton next to it, `<file without extension>.flo`. It won't overwrite an existing `.flo` file. The skeleton holds:
- the facts, as `;` comments. For a snapshot: the banking, the CPU registers, the stack, the IRQ/BRK/NMI vectors (and the hardware vectors while the KERNAL is banked out), each marked ROM, RAM or untouched RAM, changed KERNAL vectors, the video setup (VIC bank, mode, screen, character set or bitmap, sprites), the interrupt sources, the BASIC program and its `SYS`, and a patched CHRGET. For a `.prg` or `.bin`: the load range and the `SYS` of a BASIC stub. The video and VIC interrupts are only read from x64sc snapshots of VICE 3.x;
- for the C128: an x128 snapshot gives the MMU configuration instead of `$01`, the shared RAM, the C128's vectors and its BASIC program (from `$2d` and `$1210`), and the C128 includes. For bank 1 (`$10000-$20000`), the RAM vectors and the BASIC program are left out, as they are bank 0's, and the bank is read as all RAM. A `.prg` or `.bin` is a C128 program with `c128` last: its BASIC stub at `$1c01` and `include c128.flo`, without the BASIC ROM when the program loads over it. A `.prg` at `$1c01` without `c128` gets a comment saying so;
- the `deflower` line, with the options given;
- `code` lines for the entry points found (`snapshot_pc`, `irq`, `nmi`, ...), except those in ROM, the zero page or untouched memory;
- `untouched_xxxx` ranges from `$0400` up that still hold VICE's power-on pattern, and `unused_xxxx` ranges that hold only zeroes. Deflower warns when an instruction refers into one of them, as that range is in use after all;
- the includes that match the banking.

### Looking at the bytes: `--dump`

Prints the range as hex, 16 bytes a line from its start, then as PETSCII and as screen codes. Both text columns read the bytes with the lower/upper case character set and show every character that has a printable counterpart (letters, digits, punctuation, `£↑←`, reversed or not), graphics and control codes as `.`. Memory the file doesn't load shows as `..`. The range can be pasted from a verify `gap` line.

For a snapshot, `--dump <file.vsf> vic` prints the 64 VIC registers (`$d000-$d03f`, as last written), 16 a line, and `--dump <file.vsf> colour` the colour RAM (`$d800-$dbe7`): a line of 40 hex digits, the colour of each character, for each of the 25 screen rows. Both read the snapshot's `VIC-II` module (x64sc, VICE 3.x, version 1.3) and fail for any other.

### Searching: `--find`

Searches the file's memory, or the range after `in`, and prints each hit's address, kind, and the 8 bytes from there.
- One number above 255, or one hex number of 3 or 4 digits, is an address. It is found as a word (`addr`), as the address minus one (`rta`, an `rts` dispatch table), and as a low and a high byte at the same index in two tables 2 to 256 bytes apart (`lo/hi`).
- Anything else is a byte sequence: `--find game.prg '$a9 $00 $8d'`.

### Finding text: `--strings`

Lists the stretches that read as PETSCII (`ascii`) or screen codes (`screencode`): at least 6 characters besides spaces (or `min <n>`), at least half of them letters and half of them different, the letters in one case apart from a capital starting a word. Each prints as a line to paste into the `.flo` file, then the text:
- `$c100 ascii[until $00]` when it ends in `$00` or `$ff`;
- `$c100 ascii[lengthbyte]` when its length comes before it;
- `$c100-$c10c ascii` otherwise.

These are only candidates.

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

### `deflower <file> [<part>] [at <address>]`

Starts a run: loads a file, relative to the `.flo` file's directory. The lines after it, up to the next `deflower` line, annotate that binary, and its output is `out/<file without extension>.asm`. It must come before any annotation line. The file is one of:
- a `.vsf` VICE snapshot: its 64K of RAM; of an x128 snapshot, RAM bank 0;
- a `.prg`: a 2-byte load address, then the bytes. `at` loads them at another address;
- a `.bin`: only the bytes, loaded at the `at` address, which it needs: `deflower kernal.bin at $e000`.

The part picks some of a `.prg` or `.bin`: the start of an annotation line, a place and a type, here for a `.prg`'s addresses or a `.bin`'s offsets. A range takes those bytes, a type with a size that many elements, and a place without either runs to the end of the file. The part loads where it is, or at `at`:

```
deflower cartridge.bin $50 byte[$2000] at $8000
deflower game.prg $378b-$3801 at $0111
deflower stub.bin $3 at $0801
```

A snapshot's part is in 24-bit addresses, the bank above the low 16 bits, as the C128's monitor writes them: `$10400` is `$0400` in bank 1. `deflower tws.vsf $10000-$20000` loads an x128 snapshot's RAM bank 1 as the CPU sees it, with the RAM the banks share (as the MMU's RAM configuration register, `$d506`, sets it) from bank 0; a smaller range loads that piece of the bank. A C64 snapshot has bank 0 only. The run's annotations still use 16-bit addresses.

A part sized by `code`, `until` or `lengthbyte`, or by both an end and a size, or a snapshot's part across banks, is an error.

A file that runs past `$ffff` is an error.

Runs in the same `.flo` file are independent, but they share labels: a run gets the labels the others give (with their own lines, not from an include) to memory they load and it doesn't. A loader's `jmp $1c52` then prints the main part's `start`, without a warning. They are weak, like included labels: printed as a define only when used, and none where the run has a label of its own there, where the other runs disagree, or where the run uses the name elsewhere.

### `load <file> [<part>] [at <address>]`

Loads one more `.prg` or `.bin` into the run, with the options of the `deflower` line, e.g. a program's second part or the overlay it loads at run time:

```
deflower game.prg
load levels.prg
load music.bin at $1000
```

It also puts code where it runs, when the program copies it there first: the stack page, the tape buffer, under a ROM. Load that part of the `.prg` again at the address the code runs at, and the code is traced there, in the same output, with the calls to it resolved:

```
deflower game.prg
load game.prg $378b-$3801 at $0111
$0111 code move_up
```

The bytes at their load address stay as they are, data or a gap.

The files load in order, the `deflower` line's first, and a later one wins where they overlap, without a warning: a part can patch another, or a snapshot. The run's output is still the one `.asm`, with each part under its own `*=` origin. A `load` line comes after a `deflower` line and only in the `.flo` file itself, not in an included one or in a block.

The words `load` and `at` are only keywords on a `deflower` or `load` line: elsewhere they can be labels, like the KERNAL's `load`.

### `include <file>`

Reads the lines of another `.flo` file into the current run, e.g. a machine's I/O registers and ROM routines. The file is looked up relative to the including file; when there is none, a file built into Deflower is used:
- `c64.flo`: all of the C64 pieces below, the view with `$01 = $37`;
- `c64_zeropage.flo`;
- `c64_system.flo`: `$0100-$0800`, the stack, KERNAL workspace and vectors, the screen;
- `c64_io.flo`;
- `c64_basic.flo`;
- `c64_kernal.flo`;
- `c128.flo`: all of the C128 pieces below, bank 0 with the MMU configuration `$00`;
- `c128_zeropage.flo`;
- `c128_system.flo`: `$0100-$1300`, the stack, the KERNAL's RAM routines (`fetch`, `stash`, `cmpare`, `jsrfar_ram`, `jmpfar_ram`), vectors, the 40 column screen, BASIC's stack, the function keys;
- `c128_io.flo`: the VIC-IIe, SID, MMU (`$d500` and `$ff00-$ff04`), VDC and CIAs;
- `c128_basic.flo`: BASIC 7.0 at `$4000-$bfff`, its math jump table at `$af00` and the monitor;
- `c128_kernal.flo`: the screen editor's jump table at `$c000`, the KERNAL's at `$ff47-$fff5`, the interrupt entries at `$ff05`/`$ff17`.

The routines called with data after the `jsr`, like `primm`, are `banked` lines without a parameter list: give the program's calls a `code` line with one where the data matters.

Included files may include others, but can't contain `deflower` lines.

A VICE snapshot holds the RAM only, not the ROMs or the I/O banked over it, so without these lines a jump into the KERNAL traces the RAM underneath. Include the pieces the program has banked in.

Included lines are weak: any line of the including file that covers the same memory or names the same address wins, whatever the order, and an included element it overlaps is dropped. Included areas still stop the code tracing. Included virtual areas and included labels on memory no area covers are only printed when an instruction's operand or an `.addr` value refers to them.

### `; text` or `# text`

A comment, on a line of its own (not after an annotation). It is printed above the next annotation line's address in the output; consecutive comment lines stay together.

### Annotation lines

```
<address or range> [virtual] [<type>[<size>]] [<label>] [(<parameters>)] [noreturn] [export <file>] [{]
```

The parts come in exactly this order, each at most once:

- **address**: `$hex` (either case) or decimal, e.g. `$c000`, `49152`.
  **range**: `start-end`, with the end EXCLUSIVE (`$c006-$c008` is two bytes). A range sets the element count to whatever fits; a `[size]` on the same line is ignored.
- **virtual**: memory the program uses but doesn't contain (I/O, zero page, screen). Output as a `.virtual` reservation, not as data. A data element on memory the binary doesn't load is made virtual anyway, with a warning, so it isn't printed as zero bytes.
- **type**:
  - `screencode` or `ascii`: text. It prints as `.text`: `screencode` in Commodore screen codes (64tass's `"screen"` encoding), `ascii` in Commodore ASCII (64tass's `"none"`); as `.null` when sized by `[until $00]` and as `.ptext`, on one line, when sized by `[lengthbyte]`.
  - `byte`, `word`, `long` (24 bits), `dword`.
  - `addr`: a 16-bit address, printed as `.addr` with the label of the address it holds. Code that stores both halves of a constant address into an `addr` (four instructions in a row: an immediate load and a store per half) labels that address and prints the loads as `#<label` and `#>label`.
  - `rta`: a 16-bit address minus one, as an `rts` dispatch table holds it: printed as `.rta` with the label of the address plus one, which is traced as code.
  - `sbyte`, `sword`, `slong`, `sdword`: signed numbers, printed as `.char`, `.sint`, `.lint` and `.dint`, e.g. `.char -3`.
  - `code`: an entry point to trace from; any `[size]` is ignored.

  A range without a type is a placeholder: printed as bytes, but a later, more specific line may narrow part of it without a conflict. A single address without a type only names (or comments) that address and covers no memory, so it can sit inside another line's array or word, e.g. a high score on the screen. Inside an array, a word or an instruction, a label is printed as `label = $addr` after it.
- **size**:
  - `[n]`, the element count, e.g. `byte[8]`. `n` is a number, or `*` and `+` over numbers (`*` binds tighter, no parentheses): `byte[$af]`, `byte[40*21]`, `byte[40*19+5]`. A count of 0 (or a range too short for one element) is an error.
  - `[until n]`: the elements up to and including the first one that holds `n`, e.g. `ascii[until $00]` for a null-terminated string. No such element before memory the binary doesn't load is an error.
  - `[lengthbyte]`, only for one-byte types: a byte holding the number of elements after it, then those elements, e.g. `ascii[lengthbyte]` for a `.ptext` string.
- **label**: a name for the address, from `[A-Za-z0-9._?]`. It can't be a reserved word: `deflower`, `include`, `virtual`, `banked`, `selfmod`, `export`, `screencode`, `ascii`, `byte`, `word`, `long`, `dword`, `addr`, `rta`, `sbyte`, `sword`, `slong`, `sdword`, `code`, `until`, `lengthbyte`, `noreturn`.
- **(parameters)**, only on a code line: the data that follows every `jsr` to this address in memory, which the routine reads and steps over, as a comma-separated list of `<type>[<size>] [<name>]`, e.g. `$2c75 code print_inline (ascii[until $ff] text)`. At each call site the data is registered, the names are printed after the `jsr`, and the tracing carries on after the data. A data line at a call site wins over the list for that call; the tracing then carries on after that line's data.
- **noreturn**, only on a code line: a `jsr` to this address doesn't return, so nothing after the call (or after its parameters) is traced.
- **export `<file>.bin`** or **export `<file>.prg`**: writes the memory the line covers to `out/<file>.bin`, or to `out/<file>.prg` after a 2-byte load address (the region's start), and puts `.binary "<file>.bin"` (or `.binary "<file>.prg", 2`, skipping the load address) there in the output instead of the data. Only for a data line (a range or a type, not code, not virtual) of the `.flo` file itself, not an included one; each file name once per `.flo` file. The region is fixed data: the code tracing stops at it, even without a type, and labels inside it are printed as `label = $addr` after it.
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

### `<address> selfmod <label>`

Names the operand of self-modifying code: the instruction at the address, whose operand bytes another instruction writes or modifies (a branch aside). Such an operand otherwise prints as a number, since it is only what the binary holds, with a comment saying who sets it, and names nothing. With the line it prints the label, plus or minus the distance to the value the binary holds there: `lda voice_1_notes + $1000, y`. The label is one of the `.flo` file's, or a banked name, and gets the cross-reference.

A line that isn't on an instruction with an address operand, or names no label, is an error; one on an instruction that no traced code writes is a warning, as that code may not be found yet. Takes nothing else: no range, type or `virtual`.

```
$c1db selfmod voice_1_notes
```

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

// One statement per line. A comment attaches to the next annotation line.
statement   : COMMENT? NL                                    # blank
            | 'deflower' image NL                            # deflower
            | 'load' image NL                                # load
            | 'include' file=ID NL                           # include
            | '}' NL                                         # endBlock
            | annotation NL                                  # line
            ;

// A file to load into memory: a .vsf as a whole, a .prg at its own address
// unless 'at' says otherwise, a .bin at the 'at' address. A place picks a
// part: a .prg's addresses, a .bin's offsets; a type sizes it like a data
// line, and without an end or a type the part runs to the end of the file.
image       : file=ID (part=place size=dataType?)? ('at' address=number)? ;

annotation  : at=place 'virtual'? 'banked'? 'selfmod'? type=dataType? label=name?
              parameters? 'noreturn'? ('export' exportFile=ID)? '{'? ;

// The words of the 'load' line are only keywords there.
name        : ID | 'load' | 'at' ;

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
COMMENT : [;#] ~[\r\n]* ;
NL      : [\r\n]+ ;
WS      : [ \t]+ -> skip ;
```

## The output

`out/<binary>.asm` is 64tass source, all lowercase except labels and comments:
- code, with operands printed as labels where there is one (`label + $offset` inside an array). Targets without a `.flo` label get an automatic one: `lXXXX` for code, `dXXXX` for data, `aXXXX` for other addresses;
- the data, as `.byte`, `.word`, `.long`, `.dword`, `.addr`, `.rta`, `.char`, `.sint`, `.lint`, `.dint`, `.text`, `.null`, `.ptext` and `.binary`, and the placeholders and loaded memory nobody claimed as `.byte`;
- `.virtual` blocks for the virtual areas;
- `*=` at every jump in the addresses;
- labels on memory that isn't loaded, inside an array or inside an instruction as `label = $addr` defines;
- above each label, the instructions that refer to it, named by the routine they are in: `; called by:`, `jumped to by:`, `read by:`, `written by:`, `modified by:`;
- self-modified operands as numbers with `; operand set by <routine>`, unless a `selfmod` line names them;
- an illegal opcode that has the mnemonic and addressing mode of another one, which an assembler picks instead (the legal one, else the lowest), as its bytes with the instruction in a comment: `.byte $eb, $01 ; sbc #$01`. These are `$eb` (`sbc #`), `$2b` (`anc #`) and the extra `nop`s.

Illegal opcodes need 64tass's `-i` (`--6502`) option: `64tass -i -o game.prg out/game.asm`.

The warnings point at suspect spots without stopping the output, as `warning: $addr: text`: a flow into data, into the middle of an instruction or into memory the binary doesn't load, a `jsr` that returns into data, an instruction that runs into another area or past the end of the binary, a jam, a data line on memory the binary doesn't load, and an operand that refers into an `untouched_` or `unused_` range of the skeleton.

Flows from two or more places into the same target and the same kind of memory print as one line at the target, the places grouped by how they get there (the mnemonic, `fall through`, `return` for a `jsr` returning, `rta`):

```
warning: $0250 (l0250): 4 flows go into memory the image doesn't load: jsr $c000, $c003, $c008; jmp $c00b
```

After the warnings come the hints, lines to paste. A loop that copies a block of the binary to memory it doesn't load, where code is called or jumped to, gives the `load` line that puts the block where it runs (see `load`):

```
hint: $0822 copies $0876-$0945 to $00f7-$01c6: load 3dgolf.prg $0876-$0945 at $00f7
```

The loop is an `lda` and `sta` indexed by the same register, stepped by `inx`/`dex`/`iny`/`dey` (maybe after a `cpx`/`cpy #`), and a branch or `jmp` back to after an immediate load of that register. A `beq` between the `lda` and the `sta` makes it copy up to a zero byte. The `load` part is only there when a `.prg` loaded at its own address holds the block.

Two flows into data are not suspect and don't warn:
- the BIT skip trick: an instruction falls through into a one-byte data line holding `$2c` (`bit abs`) or `$24` (`bit zp`), whose operand is an instruction other code jumps to. Type the `$2c` as `byte` and give the hidden instruction a `code` line (or let a `jsr` reach it); the flow goes on after the `bit`'s operand, as the CPU does;
- a branch whose flag the instruction right before it sets: `lda`/`ldx`/`ldy #` before `beq`, `bne`, `bmi` or `bpl`, and `clc`, `sec` or `clv` before a carry or overflow branch (`lda #$00` / `beq` and `clc` / `bcc` are relocatable `jmp`s). The way such a branch can't go isn't followed into declared data, like a table after it. Elsewhere it is still traced, so dead code stays code.
