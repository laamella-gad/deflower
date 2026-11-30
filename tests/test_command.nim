## The command line: `--help` and the usage.

import std/[os, sequtils, strutils, unittest]
import deflower, flower
import deflower/printing

suite "command":
  var printed, errors: seq[string]

  setup:
    printed = @[]
    errors = @[]
    printOut = proc (line: string) = printed.add line
    printErr = proc (line: string) = errors.add line

  teardown:
    printOut = proc (line: string) = stdout.writeLine(line)
    printErr = proc (line: string) = stderr.writeLine(line)

  test "--help prints the manual and succeeds":
    for flag in ["--help", "-h"]:
      printed = @[]
      check command(@[flag]) == 0
      check errors.len == 0
      check printed[0].startsWith("Deflower disassembles")
      check printed.anyIt("--strings" in it)
      check printed.anyIt("[until $xx]" in it)
      check printed[^1] == "The full manual is README.md."

  test "no arguments print the usage and fail":
    check command(@[]) == 2
    check printed.len == 0
    check errors[0] == "Usage: deflower [--verify] [--watch] [--c] <file.flo>"
    check errors[^1] == "       deflower --help"

  test "an unknown flag prints the usage and fails":
    check command(@["--frobnicate", "game.flo"]) == 2
    check errors[0].startsWith("Usage:")

  test "--find takes a byte sequence as one argument or as several (issue 0154)":
    let file = currentSourcePath.parentDir / "resources" / "3dgolf_snap" / "3dgolf_snap.vsf"
    check command(@["--find", file, "$a9 $00 $8d", "in", "$0800-$1000"]) == 0
    let quoted = printed
    printed = @[]
    check command(@["--find", file, "$a9", "$00", "$8d", "in", "$0800-$1000"]) == 0
    check quoted == printed
    check quoted == @["$0878 bytes  a9 00 8d 21 d0 85 fb a9"]

  test "pasted gap lines in one argument are several ranges (issue 0153)":
    let file = currentSourcePath.parentDir / "resources" / "1nvader" / "1nvader.prg"
    check command(@["--dump", file, "gap $0820-$0824\ngap $0830-$0832\n"]) == 0
    let pasted = printed
    printed = @[]
    check command(@["--dump", file, "$0820-$0824", "$0830-$0832"]) == 0
    check pasted == printed
    check pasted.len == 3

  test "flower --help prints its manual and succeeds":
    check flower(@["--help"]) == 0
    check printed[0].startsWith("Flower runs")
    check printed[^1] == "The full manual is README.md."

  test "flower without a file prints the usage and fails":
    check flower(@[]) == 2
    check errors[0] == "No file"
    check errors[1].startsWith("Usage: flower <file>")

  test "flower rejects an unknown flag and a missing value":
    check flower(@["game.prg", "--frobnicate", "1"]) == 2
    check errors[^1] == "Unknown flag: --frobnicate"
    check flower(@["game.prg", "--until"]) == 2
    check errors[^1] == "No value for --until"

