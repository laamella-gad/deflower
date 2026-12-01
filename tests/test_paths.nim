## File paths in .flo lines (issue 0127) that a snippet can't hold: absolute
## ones, which depend on where the test runs. And the output directories of
## two .flo files in one directory (issue 0148).

import std/[os, strutils, tempfiles, unittest]
import deflower/[printing, runner]

suite "paths":
  var printed: seq[string]
  var dir: string

  setup:
    printed = @[]
    printOut = proc (line: string) = printed.add line
    printErr = proc (line: string) = printed.add line
    dir = createTempDir("deflower", "")

  teardown:
    printOut = proc (line: string) = stdout.writeLine(line)
    printErr = proc (line: string) = stderr.writeLine(line)
    removeDir(dir)

  test "deflower, load and include take an absolute path":
    createDir(dir / "binaries" / "with space")
    createDir(dir / "work")
    # rts at $c000, and jmp $c000 at $c100.
    writeFile(dir / "binaries" / "game.prg", "\x00\xc0\x60")
    writeFile(dir / "binaries" / "with space" / "high.bin", "\x4c\x00\xc0")
    writeFile(dir / "binaries" / "names.flo", "$c000 done\n")
    writeFile(dir / "work" / "game.flo", "deflower " & dir / "binaries" / "game.prg" & "\n" &
        "load \"" & dir / "binaries" / "with space" / "high.bin" & "\" at $c100\n" &
        "include " & dir / "binaries" / "names.flo" & "\n" &
        "$c100 code start\n")
    check deflower(dir / "work" / "game.flo", true)
    let output = readFile(dir / "work" / "game_out" / "game.asm")
    check "\t\tjmp done" in output
    check printed[^2] == "Verify game_out/game.asm: 4 bytes emitted, 0 differ, 0 virtual, 0 gaps"
    check printed[^1] == "  code 4, text 0, typed data 0, plain bytes 0, auto labels 0"

  test "an include cycle is caught however the lines name the file":
    createDir(dir / "sub")
    writeFile(dir / "game.prg", "\x00\xc0\x60")
    writeFile(dir / "sub" / "a.flo", "include ../sub/a.flo\n")
    writeFile(dir / "game.flo", "deflower game.prg\ninclude " & dir / "sub" / "a.flo" & "\n")
    check not deflower(dir / "game.flo")
    check printed.join("\n").contains("include cycle: game.flo -> " & dir / "sub" / "a.flo" & " -> ../sub/a.flo")

  test "two .flo files in one directory write to directories of their own (issue 0148)":
    writeFile(dir / "game.prg", "\x00\xc0\x60")
    writeFile(dir / "game.flo", "deflower game.prg\n$c000 code start\n")
    writeFile(dir / "other.flo", "deflower game.prg\n$c000 code begin\n")
    check deflower(dir / "game.flo")
    check deflower(dir / "other.flo")
    check deflower(dir / "game.flo")
    check "start" in readFile(dir / "game_out" / "game.asm")
    check "begin" in readFile(dir / "other_out" / "game.asm")
    check not dirExists(dir / "out")
