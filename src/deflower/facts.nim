## What the passes after the annotations find out about the program (issue
## 0192): derived from the model, read by the later passes and the writers.

import std/[sets, tables]

type
  ResolvedRefers* = object
    ## What a refers line (issue 0152) names an instruction's operand by.
    name*: string
    labelAddress*: int
      ## The address the name stands for: its label's, or the operand's for
      ## a name of its own.

  Facts* = object
    zeroPagePointers*: seq[int]
      ## The zero-page pairs used through `(zp), y` or `(zp, x)` that no
      ## .flo line of the file's own declares (issue 0107): addresses for
      ## the address setups, listed in the map.
    callParameters*: Table[int, seq[string]]
      ## The parameter names of the inline data after each jsr a parameter
      ## list declared it for (issue 0068), by the jsr's address.
    hiddenEntries*: HashSet[int]
      ## The instructions hidden in the operand bytes of another one, like a
      ## BIT skip's (issue 0145), traced but printed only as a label.
    callsByReturnAddress*: Table[int, int]
      ## The jsr each call with inline data returns from, by the address it
      ## returns to, after the data (issue 0068).
    lowByteSetups*: Table[int, int]
      ## The address an address setup (issue 0074) builds, by the address of
      ## the immediate load of its low byte, and of its high byte.
    highByteSetups*: Table[int, int]
    usedBanked*: HashSet[int]
      ## The banked targets (issue 0102) a jsr, jmp, branch or rta goes to.
    operandWriters*: Table[int, seq[int]]
      ## The instructions that write or modify an instruction's operand
      ## (issue 0106), by the address of the instruction they change, sorted.
    refers*: Table[int, ResolvedRefers]
      ## The resolved refers lines, by the instruction's address; both
      ## immediates of an address setup.
    refersDefines*: Table[string, int]
      ## The names refers lines bring in, which name no label, with the
      ## address each defines.
    routineStarts*: HashSet[int]
      ## The code that starts a routine (issue 0195): the first bytes of the
      ## instructions, hidden ones too, whose label `startsRoutine`. The
      ## cross-references name a referrer by it, the map splits code at it
      ## and the C writer starts its functions there, and more.
    scopeStarts*: seq[int]
      ## The labels printed as `label:` that aren't cheap local, by address:
      ## each starts the 64tass scope of the cheap local labels after it
      ## (issue 0143).

proc operandModified*(facts: Facts, address: int): bool =
  ## True when another instruction writes the operand of the instruction at
  ## `address` (issue 0106), so it names nothing.
  address in facts.operandWriters
