---
title: C output: labels named like m6502.h macros break the build
status: done
labels: bug
---

`keywords` (`c_writer.nim:38-45`) doesn't reserve the `m6502.h` macro names. With `$02 sec` and `$c007 tax`
gcc fails: `"sec" redefined`, `macro "tax" passed 1 arguments`. Also `clc`, `inx`, `pha`, `nop`, `bit_mem`, ...

Also:
- banked names (line 614) skip the keyword check;
- the `<base>_XXXX` segment array names aren't in `globals`;
- C23 keywords (`bool`, `true`, `false`, `typeof`, ...) are missing.

Found by a code review; reproduced (inputs in `/tmp/claude-1000/-home-danny-IdeaProjects-deflower/e1a59f17-706b-4e4f-b3b2-5a62ac23751d/scratchpad/cw/`).

Done when: every name `m6502.h` defines, and the C23 keywords, are renamed like the other keywords, with a C
snippet.

## Closing note

`keywords` adds the C23 keywords and every name `m6502.h` defines as a macro or a `static` function, read from the header at compile time (`headerNames`). Banked names go through the same check (`bankedName`), and the segment arrays' names (`imageSegments`) are reserved before the labels are named. README says so. Snippet: `c/macro-names.txt`.
