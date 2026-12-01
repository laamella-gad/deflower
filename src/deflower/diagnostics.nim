## The errors and warnings a run collects (issue 0192). An error stops the
## run's output; a warning doesn't.

import printing

type
  Warning* = object
    ## A suspect spot the analysis found (issue 0077), printed after the run
    ## as "warning: $addr: text".
    address*: int
    text*: string

  Diagnostics* = object
    errors*: seq[string]
    warnings*: seq[Warning]
      ## Suspect spots, by address; they don't stop the output (issue 0077).

func `$`*(warning: Warning): string =
  "warning: " & asHexWord(warning.address) & ": " & warning.text

proc warn*(diagnostics: var Diagnostics, address: int, text: string) =
  diagnostics.warnings.add Warning(address: address, text: text)
