---
title: Allow full file paths in the file names of .flo lines
status: done
labels: enhancement
---

A `.flo` file can only name a file in its own directory. The file names of `deflower`, `load`, `include` and `export` lines are an `ID` token, `[A-Za-z0-9._?]+` (`src/deflower/flo/flo.ldb:47`), so a `/` stops the line:

```
deflower original/grotten.prg
```

```
Failed to parse grotten.flo:
line 6: unexpected '/'
```

Quoting the name doesn't help either (`unexpected '"'`).

Found in grotten_van_oberon (`/home/danny/IdeaProjects/grotten_van_oberon`): the reference PRGs were moved out of the project root into `original/`, but the Deflower input had to stay next to `grotten.flo`. The project now keeps `grotten.flo`, `grotten.prg` and `out/` together in `disasm/` as a workaround.

Done when:
- `deflower`, `load` and `include` accept a relative path (`original/grotten.prg`, `../shared/c64_extra.flo`), still resolved against the `.flo` file's directory (`runner.nim:13`, `basePath / image.name`).
- They accept an absolute path too (`/home/danny/c64/games/grotten.prg`), used as it is, so a `.flo` file can name a binary that lives anywhere, like a snapshot in VICE's directory. Decide whether `~/` expands to the home directory.
- An `include` with a path is looked up on disk only, never among the built-in includes, which have plain names.
- The watcher (`--watch`) watches files named by an absolute path as well.
- The output name is still `out/<file name without extension>.asm`, from the last part of the path, not `out/original/grotten.asm`.
- `export` file names stay plain names (they go to `out/`), or a path there is rejected with a clear error.
- Spaces in names are optional: a quoted name (`"my game.prg"`) would cover them, if wanted.
- `README.md` ("The .flo format") says what a file name may be, and tests cover a `deflower` and a `load` line with a subdirectory and with an absolute path, and an `include` with a path.

## Closing note

The grammar's `fileName` (`flo.ldb`) is the file of a `deflower`, `load` and `include` line: a plain name (`ID`), a path with a `/` in it (`PATH`, which may also hold `~` and `-`; it needs the `/` so a decimal range like `1000-2000` still reads as numbers) or a name in double quotes (`STRING`), any character but a quote. A relative path is resolved against the directory of the `.flo` file the line is in, an absolute one used as it is (`runner.loadFiles`, `flo_reader.includeFile`). `~/` is not expanded. Only a plain name can be a built-in include. Include cycles are found by the files' full paths, so two spellings of one file are one file. The output is named after the last part of the path. `export` keeps a plain name: a path there says `expected a file name without a directory`, and an unclosed quote says `a quoted file name needs a closing quote on its line`. `--init` quotes a file name a plain name can't hold. The watcher watches the resolved paths, so absolute ones too.

Tests: snippets `short/filepaths.txt` (a subdirectory, a quoted name with a space, an include from a subdirectory that goes `../`), `short/invalid/file-names.txt`, `init/quoted-name.txt`, and `tests/test_paths.nim` for absolute paths and an include cycle spelled two ways.
