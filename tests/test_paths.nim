## File paths in .flo lines (issue 0127) that a snippet can't hold: absolute
## ones, which depend on where the test runs.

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
    let output = readFile(dir / "work" / "out" / "game.asm")
    check "\t\tjmp done" in output
    check printed[^1] == "Verify out/game.asm: 4 bytes emitted, 0 differ, 0 virtual, 0 gaps"

  test "an include cycle is caught however the lines name the file":
    createDir(dir / "sub")
    writeFile(dir / "game.prg", "\x00\xc0\x60")
    writeFile(dir / "sub" / "a.flo", "include ../sub/a.flo\n")
    writeFile(dir / "game.flo", "deflower game.prg\ninclude " & dir / "sub" / "a.flo" & "\n")
    check not deflower(dir / "game.flo")
    check printed.join("\n").contains("include cycle: game.flo -> " & dir / "sub" / "a.flo" & " -> ../sub/a.flo")
