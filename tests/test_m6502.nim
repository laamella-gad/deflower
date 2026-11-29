## Runs the m6502.h unit tests in tests/c/test_m6502.c, compiled with gcc
## and, when it is installed, with oscar64 in its emulator.

import std/[os, osproc, strutils, tempfiles, unittest]

const source = currentSourcePath.parentDir / "c" / "test_m6502.c"

suite "m6502.h":
  test "gcc":
    let dir = createTempDir("deflower", "")
    defer: removeDir(dir)
    let (compiled, compileCode) = execCmdEx("gcc -std=c99 -Wall -Wextra -Werror -o " &
      quoteShell(dir / "test_m6502") & " " & quoteShell(source))
    check compileCode == 0
    if compileCode != 0: echo compiled
    else:
      let (output, code) = execCmdEx(quoteShell(dir / "test_m6502"))
      check code == 0
      check output.strip.endsWith("0 failed")
      if code != 0: echo output

  test "oscar64":
    let oscar64 = findExe("oscar64")
    if oscar64 == "": skip()
    else:
      let dir = createTempDir("deflower", "")
      defer: removeDir(dir)
      for level in ["-O0", "-O2"]:
        let (output, code) = execCmdEx(quoteShell(oscar64) & " -e " & level & " -o=" &
          quoteShell(dir / "test_m6502.prg") & " " & quoteShell(source))
        check code == 0
        check "Emulation result 0" in output
        if "Emulation result 0" notin output: echo level, "\n", output
