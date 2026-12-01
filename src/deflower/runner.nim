## Runs a .flo file through the pipeline: `configure` turns it into
## Subjects in two phases - parse the file into runs (flo_reader), then for
## each run load its memory image (loaders) and apply its annotations in
## order (annotator) - and `run` analyses and writes each one.

import std/[algorithm, os, sequtils, strutils, sugar]
import printing, subject, flo_lines, annotator, flo_reader, loaders, flow_analyser, finders, operands, result_writer, memory_map, verifier, c_writer

proc loadFiles(subject: Subject, run: DeflowerRun, basePath: string, files: var seq[string]) =
  ## Loads the run's file, then its 'load' lines' files on top, each winning
  ## where it overlaps the earlier ones (issue 0083).
  for image in @[run.image] & run.loads:
    let path = if image.name.isAbsolute: image.name else: basePath / image.name
    if path notin files:
      files.add path
    loadImage(path, image, subject.image)

proc outputDirectoryName*(flowerFile: string): string =
  ## The directory a .flo file's runs write into, next to it: its name
  ## without the extension, then `_out` (issue 0148).
  splitFile(flowerFile).name & "_out"

type
  Job* = object
    ## A run's Subject and where its output goes (issue 0192).
    subject*: Subject
    outputPath*: string
      ## The .flo file's output directory.
    basePath*: string
      ## The .flo file's directory, which messages name files relative to.
    outputFileName*: string
      ## The .asm file's name; the other files take its name.
    flowerFile*: string
      ## The .flo file, as given.

func outputName(job: Job, extension: string): string =
  ## The path of the run's output file with this extension, like ".map".
  job.outputPath / job.outputFileName.dup(removeSuffix(".asm")) & extension

proc configure*(flowerFile: string, files: var seq[string]): seq[Job] =
  ## The runs of the .flo file. Adds the paths of the files they are made
  ## from, besides the .flo file itself, to `files`, as far as it gets when
  ## it fails: the .flo files it includes from disk and the binaries.
  let path = absolutePath(flowerFile)
  let basePath = parentDir(path)
  for run in readFlo(path, extractFilename(path), files):
    let subject = newSubject()
    result.add Job(subject: subject, outputPath: basePath / outputDirectoryName(path), basePath: basePath,
        outputFileName: outputFileNameFor(run.image.name), flowerFile: flowerFile)
    subject.loadFiles(run, basePath, files)
    # The banked names first, so an rta line can't trace into the RAM under
    # one (issue 0102). Then the including file's own lines, so the included
    # ones, which only win over each other (`wins`), fill in what those
    # leave open (issue 0078). The sort is stable, so the lines keep their
    # order otherwise.
    let annotations = run.annotations.sorted(proc (a, b: Annotation): int =
      cmp((not a.banked, not a.origin.isOwn), (not b.banked, not b.origin.isOwn)))
    for annotation in annotations:
      subject.annotate(annotation)
    subject.settleAnnotations()

proc configure*(flowerFile: string): seq[Subject] =
  var files: seq[string]
  configure(flowerFile, files).mapIt(it.subject)

proc write(job: Job): string =
  ## Writes the .asm, the exported binaries, the .map and the .vs of the run, and
  ## returns the path of the .asm.
  let subject = job.subject
  let asmFile = job.outputPath / job.outputFileName
  printOut("Writing " & relativePath(asmFile, job.basePath))
  writeFile(asmFile, writeAssembly(subject))
  for region in subject.exports:
    let binFile = job.outputPath / region.fileName
    printOut("Writing " & relativePath(binFile, job.basePath))
    writeFile(binFile, cast[string](subject.bytesOf(region)))
  let mapFile = job.outputName(".map")
  printOut("Writing " & relativePath(mapFile, job.basePath))
  var map = ""
  for line in mapLines(subject):
    map.add line & "\n"
  writeFile(mapFile, map)
  let labelFile = job.outputName(".vs")
  printOut("Writing " & relativePath(labelFile, job.basePath))
  var labels = ""
  for line in viceLabels(subject):
    labels.add line & "\n"
  writeFile(labelFile, labels)
  asmFile

proc writeCFiles(job: Job, c: var CWriter) =
  ## Writes the run as C, and m6502.h next to it (issue 0158), and the
  ## .h files that hold the exported files' bytes (issue 0164).
  let (text, untranslated, headers) = c.writeC(extractFilename(job.flowerFile))
  let cFile = job.outputName(".c")
  printOut("Writing " & relativePath(cFile, job.basePath) & " (" & $untranslated & " untranslated)")
  writeFile(cFile, text)
  writeFile(job.outputPath / "m6502.h", c_writer.header)
  for (name, contents) in headers:
    writeFile(job.outputPath / name, contents)

type
  Outcome* = enum
    ## How a run of a .flo file went.
    oFine
      ## Written, and verified when asked.
    oNotVerified
      ## Written, but it doesn't verify.
    oFailed
      ## A run has errors: its output isn't written.

proc analyse(subject: Subject) =
  ## The analysis passes, in order, each with what it reads and writes.
  # Code entries, annotations -> instruction areas, auto labels, flow
  # targets in usedBanked, operandWriters (found again each rerun).
  analyseCodeFlows(subject)
  # (zp), y and (zp, x) operands -> zeroPagePointers.
  findZeroPagePointers(subject)
  # Instructions, addr areas, zeroPagePointers -> low/highByteSetups, labels.
  findAddressSetups(subject)
  # refersNames, labels, setups, operandWriters -> refers, refersDefines.
  resolveRefersNames(subject)
  # operandWriters, references -> the auto labels they alone made, dropped.
  dropSelfModifiedAutoLabels(subject)
  # Operands into untouched_/unused_ ranges -> warnings.
  subject.warnUsedSkeletonRanges()
  # References -> included areas, labels and comments nothing uses, dropped.
  subject.dropUnusedIncludes()
  # refers, .addr values, setups, the labels left -> usedBanked.
  subject.markUsedBankedNames()
  # Labels, usedBanked -> errors.
  subject.diagnostics.errors.add duplicateLabelErrors(subject)
  # The final labels, instructions -> routineStarts.
  findRoutineStarts(subject)
  # The final labels and layout -> scopeStarts.
  subject.findScopeStarts()
  # scopeStarts, references -> errors.
  subject.diagnostics.errors.add localLabelErrors(subject)

proc run*(flowerFile: string, verify: bool, keepOnError: bool, files: var seq[string], c = false): Outcome =
  ## Runs the .flo file at this path and adds the paths of the files it is
  ## made from to `files` (`configure`). With `c`, it also writes each run
  ## as C. With `keepOnError`, an error in any
  ## of its runs leaves its output directory as it was, rather than only skipping that
  ## run's output (issue 0057).
  result = oFine
  try:
    let jobs = configure(flowerFile, files)
    if jobs.len == 0:
      return
    for job in jobs:
      analyse(job.subject)
    let writing = not keepOnError or jobs.allIt(it.subject.diagnostics.errors.len == 0)
    # Cleared and recreated once per .flo file, before any of its (possibly
    # several) Subjects are written, so that one deflower line's run doesn't
    # delete another's output.
    if writing:
      let outputDirectory = jobs[0].outputPath
      removeDir(outputDirectory)
      createDir(outputDirectory)
    for job in jobs:
      let subject = job.subject
      # The C's layout warns too (issue 0163).
      var cWriter: CWriter
      if c and subject.diagnostics.errors.len == 0 and writing:
        cWriter = layoutC(subject, job.outputFileName.dup(removeSuffix(".asm")))
      let warnings = (subject.diagnostics.warnings & cWriter.warnings).sorted(
          proc (a, b: Warning): int = cmp(a.address, b.address))
      var printed: seq[string]
      for warning in warnings:
        let line = $warning
        if line notin printed:
          printed.add line
          printOut(line)
      if subject.diagnostics.errors.len > 0:
        for error in subject.diagnostics.errors:
          printErr(error)
        printErr("Errors detected for " & job.outputFileName & ", not writing output.")
        result = oFailed
        continue
      if not writing:
        continue
      let asmFile = write(job)
      if c:
        writeCFiles(job, cWriter)
      if verify and not verifier.verify(subject, asmFile, job.basePath) and result == oFine:
        result = oNotVerified
  except StateError as e:
    printErr(e.msg)
    result = oFailed

proc deflower*(flowerFile: string, verify = false, c = false): bool =
  ## Runs the .flo file at this path. Messages name files relative to its
  ## directory. Returns false when a run has errors or, when verifying,
  ## doesn't verify.
  var files: seq[string]
  run(flowerFile, verify, false, files, c) == oFine
