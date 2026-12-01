## The tools that look at an input file without a .flo file: `--dump`
## (Dumper), `--find` (Finder) and `--strings` (TextFinder).

import std/[algorithm, os, sequtils, sets, strutils, unicode]
import std/options
import printing, loaders, snapshot_info, vic, vicevcf

# Dumper: hex-dumps a memory range of a loadable file (issue 0097): 16
# bytes a line, from the start of the range, then the bytes as PETSCII and
# as screen codes, to spot text. Both text columns read the bytes with the
# lower/upper character set and show every character that has a printable
# counterpart, graphics as dots. Memory the file doesn't load shows as `..`.

const
  bytesPerLine = 16
  screenCodes = toRunes("@abcdefghijklmnopqrstuvwxyz[£]↑← !\"#$%&'()*+,-./0123456789:;<=>?")
    ## The lower/upper character set's characters that have a printable
    ## counterpart, from screen code $00 to $3f; graphics are dots. The set
    ## holds lowercase letters at $01-$1a and uppercase at $41-$5a.
  noCharacter = Rune(0)
  minCharacters* = 6

proc javaParseInt(text: string, radix: int): int =
  ## The number in `text`, as Java's Integer.parseInt reads it.
  let problem = "For input string: \"" & text & "\"" & (if radix == 10: "" else: " under radix " & $radix)
  var position = 0
  var negative = false
  if text.len > 0 and text[0] in {'+', '-'}:
    negative = text[0] == '-'
    position = 1
  if position >= text.len:
    raise newException(ValueError, problem)
  var value = 0
  for character in text[position .. ^1]:
    let digit =
      if character in Digits: ord(character) - ord('0')
      elif character in {'a' .. 'z'}: ord(character) - ord('a') + 10
      elif character in {'A' .. 'Z'}: ord(character) - ord('A') + 10
      else: radix
    if digit >= radix:
      raise newException(ValueError, problem)
    value = value * radix + digit
    if value > 0x80000000:
      raise newException(ValueError, problem)
  if negative: -value
  elif value > 0x7fffffff: raise newException(ValueError, problem)
  else: value

proc number*(text: string): int =
  ## A number as in a .flo file: decimal, or hex after a `$`. Raises a
  ## ValueError, like Java's NumberFormatException.
  if text.startsWith("$"): javaParseInt(text[1 .. ^1], 16) else: javaParseInt(text, 10)

proc isRangeNumber(text: string): bool =
  if text.startsWith("$"):
    text.len > 1 and text[1 .. ^1].allCharsInSet(HexDigits)
  else:
    text.len > 0 and text.allCharsInSet(Digits)

proc range*(text: string): (int, int) =
  ## A range as in a .flo file, end exclusive: $c540-$c560 or 49472-49504.
  let dash = text.find('-')
  if dash < 0 or not isRangeNumber(text[0 ..< dash]) or not isRangeNumber(text[dash + 1 .. ^1]):
    raise newException(ArgumentError, "Not a range: " & text & ", expected e.g. $c540-$c560")
  var start, finish: int
  try:
    start = number(text[0 ..< dash])
    finish = number(text[dash + 1 .. ^1])
  except ValueError as e:
    raise newException(ArgumentError, e.msg)
  if start >= finish or finish > 0x10000:
    raise newException(ArgumentError, "Not a range inside $0000-$10000: " & text)
  (start, finish)

proc ranges*(arguments: openArray[string]): seq[(int, int)] =
  ## The ranges of `--dump`, `--find` and `--strings` (issue 0153), in any
  ## number of arguments, each of them one or more ranges. A `gap` word in
  ## front of one is skipped, and a `;` and what follows it, so verify's
  ## gap lines paste as they are.
  for argument in arguments:
    for text in strutils.splitWhitespace(argument.split(';')[0]):
      if text != "gap":
        result.add range(text)

proc joinRanges(parts: seq[seq[string]]): seq[string] =
  ## The lines of each range, a blank line between those of two ranges.
  for part in parts:
    if part.len > 0:
      if result.len > 0:
        result.add ""
      result.add part

proc petsciiCharacter*(value: int): Rune =
  ## A PETSCII byte as the lower/upper character set shows it, or 0 for a
  ## control code or a graphic.
  if value >= 0x20 and value <= 0x3f:
    return screenCodes[value]
  if value >= 0x40 and value <= 0x5f:
    return screenCodes[value - 0x40]
  if value >= 0x61 and value <= 0x7a or value >= 0xc1 and value <= 0xda:
    return Rune((value and 0x1f) - 1 + ord('A'))
  if value == 0xa0 or value == 0xe0: Rune(ord(' ')) else: noCharacter

proc screenCodeCharacter*(value: int): Rune =
  ## A screen code as the lower/upper character set shows it, or 0 for a
  ## graphic or a reversed character.
  if value >= 0x80:
    return noCharacter
  if value < 0x40:
    return screenCodes[value]
  if value >= 0x41 and value <= 0x5a:
    return Rune(value - 0x41 + ord('A'))
  if value == 0x60: Rune(ord(' ')) else: noCharacter

proc orDot(character: Rune): string =
  if character == noCharacter: "." else: $character

proc dumpRange(memory: seq[int], start, finish: int): seq[string] =
  var line = start
  while line < finish:
    var hex = asHexWord(line)[1 .. ^1] & ":"
    var petscii = ""
    var screenCode = ""
    for address in line ..< line + bytesPerLine:
      if address >= finish:
        hex.add "   "
        petscii.add ' '
      elif memory[address] < 0:
        hex.add " .."
        petscii.add ' '
        screenCode.add ' '
      else:
        let value = memory[address]
        hex.add " " & hexDigits(value, 2)
        petscii.add orDot(petsciiCharacter(value))
        screenCode.add orDot(screenCodeCharacter(value and 0x7f))
    result.add (hex & "  " & petscii & "  " & screenCode).strip(leading = false)
    line += bytesPerLine

proc dump*(file: string, image: ImageFile, ranges: seq[(int, int)]): seq[string] =
  let memory = readMemoryImage(file, image)
  var parts: seq[seq[string]]
  for (start, finish) in ranges:
    parts.add dumpRange(memory, start, finish)
  joinRanges(parts)

proc vicModule(file: string): Module =
  let module = readSnapshot(file).module("VIC-II", mkVicII)
  if module.isNone:
    raise newException(ArgumentError, file & " has no VIC-II module, or one of another version than 1.3")
  module.get

proc dumpRegisters*(file: string): seq[string] =
  ## The VIC registers of a snapshot, one a line with its name and what it
  ## says (issue 0130); $d018's addresses in the bank when CIA2 isn't read.
  let module = vicModule(file)
  let cia2 = readSnapshot(file).module("CIA2", mkCia)
  let bank = if cia2.isSome: vicBank(cia2.get.portA, cia2.get.directionA) else: 0
  registerLines(module.registers, bank, cia2.isSome)

proc dumpColourRam*(file: string): seq[string] =
  ## The colour RAM of a snapshot: a line of 40 digits (the low nibbles) for
  ## each screen row.
  let vic = vicModule(file)
  if vic.colourRam.len == 0:
    raise newException(ArgumentError, file & " has no colour RAM in its VIC-II module")
  for row in 0 ..< 25:
    var text = asHexWord(0xd800 + row * 40)[1 .. ^1] & ": "
    for i in 0 ..< 40:
      text.add hexDigits(int(vic.colourRam[row * 40 + i]) and 0x0f, 1)
    result.add text

# Finder: searches the memory of a loadable file (issue 0099). A pattern
# of one number above $ff, or of one hex number with 3 or 4 digits, is an
# address: found as a little-endian word (`addr`), as the address minus one
# (`rta`, as an `rts` dispatch table holds it), and as its low and high byte
# at the same index in two tables at most 256 bytes apart (`lo/hi`). Any
# other pattern is a sequence of bytes. Memory the file doesn't load never
# matches.

const
  context = 8
  maxTableDistance = 256

proc findNumber(text: string): int =
  try:
    number(text)
  except ValueError:
    raise newException(ArgumentError, "Not a number: " & text & ", expected e.g. $c540 or $a9 $00")

proc isAddress(text: string): bool =
  (text.len in 4 .. 5 and text.startsWith("$") and text[1 .. ^1].allCharsInSet(HexDigits)) or
    not text.startsWith("$") and findNumber(text) > 0xff

proc byteValue(text: string): int =
  result = findNumber(text)
  if result > 0xffff:
    raise newException(ArgumentError, "Not a byte or an address: " & text)
  if result > 0xff:
    raise newException(ArgumentError, "Not a byte: " & text & ", an address is searched for on its own")

proc matches(memory: seq[int], at, finish: int, bytes: openArray[int]): bool =
  if at + bytes.len > finish:
    return false
  for i in 0 ..< bytes.len:
    if memory[at + i] != bytes[i]:
      return false
  true

proc hit(memory: seq[int], at: int, kind: string): string =
  ## The address and kind of a hit, then the bytes from it on, as `--dump`
  ## prints them.
  result = asHexWord(at) & " " & kind.alignLeft(6)
  var address = at
  while address < at + context and address < memory.len:
    result.add(if memory[address] < 0: " .." else: " " & hexDigits(memory[address], 2))
    inc address

proc word(value: int): array[2, int] =
  [value and 0xff, value shr 8]

proc sameTable(memory: seq[int], bounds: (int, int), lo, distance, high: int): bool =
  let hi = lo + distance
  lo >= bounds[0] and hi < bounds[1] and memory[lo] >= 0 and memory[hi] >= 0 and abs(memory[hi] - high) <= 1

proc splitTables(memory: seq[int], bounds: (int, int), address: int): seq[string] =
  ## The low byte at `lo` and the high byte at `lo + distance`, for a
  ## distance of 2 to 256 (1 is a plain word). A neighbouring pair at the
  ## same distance has to look like an entry of the same table: its high
  ## byte within 1 of this one. Without that, any low byte with the high
  ## byte somewhere after it would match. A high byte table often repeats a
  ## byte, which matches at each distance, so one line lists the high bytes
  ## of a low byte, runs as ranges (end exclusive).
  let low = address and 0xff
  let high = address shr 8
  for lo in bounds[0] ..< bounds[1]:
    if memory[lo] != low:
      continue
    var highs: seq[string]
    var runStart = -1
    for distance in 2 .. maxTableDistance + 1:
      let hi = lo + distance
      let match = distance <= maxTableDistance and hi < bounds[1] and memory[hi] == high and
          (sameTable(memory, bounds, lo - 1, distance, high) or sameTable(memory, bounds, lo + 1, distance, high))
      if match and runStart < 0:
        runStart = hi
      elif not match and runStart >= 0:
        highs.add(if runStart == hi - 1: asHexWord(runStart) else: asHexWord(runStart) & "-$" & hexDigits(hi, 4))
        runStart = -1
    if highs.len > 0:
      result.add asHexWord(lo) & " lo/hi  high byte at " & highs.join(", ")

proc findIn(memory: seq[int], pattern: seq[string], bounds: (int, int)): seq[string] =
  # A byte sequence may come as one argument, '$a9 $00 $8d' (issue 0154).
  var words: seq[string]
  for text in pattern:
    words.add strutils.splitWhitespace(text)
  let pattern = words
  if pattern.len == 1 and isAddress(pattern[0]):
    let address = findNumber(pattern[0])
    if address > 0xffff:
      raise newException(ArgumentError, "Not an address: " & pattern[0])
    for at in bounds[0] ..< bounds[1]:
      if matches(memory, at, bounds[1], word(address)):
        result.add hit(memory, at, "addr")
      if matches(memory, at, bounds[1], word((address - 1) and 0xffff)):
        result.add hit(memory, at, "rta")
    result.add splitTables(memory, bounds, address)
    result.sort()
  else:
    var bytes: seq[int]
    for text in pattern:
      bytes.add byteValue(text)
    for at in bounds[0] ..< bounds[1]:
      if matches(memory, at, bounds[1], bytes):
        result.add hit(memory, at, "bytes")

proc wholeMemory(ranges: seq[(int, int)]): seq[(int, int)] =
  if ranges.len == 0: @[(0, 0x10000)] else: ranges

proc find*(file: string, image: ImageFile, pattern: seq[string], ranges: seq[(int, int)]): seq[string] =
  ## No ranges is all of memory.
  let memory = readMemoryImage(file, image)
  var parts: seq[seq[string]]
  for bounds in wholeMemory(ranges):
    parts.add findIn(memory, pattern, bounds)
  joinRanges(parts)

# TextFinder: lists the stretches of memory of a loadable file that read
# as text (issue 0100), in PETSCII (`ascii` in a .flo file) and in screen
# codes (`screencode`), with the characters `--dump` shows. A stretch has at
# least 6 characters besides spaces (or the minimum asked for), at least
# half of them letters and at least half of them different, with the
# letters in one case apart from a capital at the start of a word; spaces at
# either end are left out. Shorter or looser stretches are mostly bytes of
# code, tables and graphics. A stretch followed by $00 or $ff prints as
# `[until $xx]`, one preceded by its length as `[lengthbyte]`, so the line
# can be pasted into a .flo file. Reversed screen codes don't count: the
# `screencode` type can't print them.

type Decoder = proc (value: int): Rune {.nimcall.}

proc character(memory: seq[int], address: int, decode: Decoder): Rune =
  ## The character at this address, or 0 when it isn't text: unloaded, not
  ## a character, or `@`, which is the zero byte in screen codes.
  let character = if memory[address] < 0: noCharacter else: decode(memory[address])
  if character == Rune(ord('@')): noCharacter else: character

proc oneCase(text: seq[Rune]): bool =
  ## Whether the letters share one case, apart from a capital at the start
  ## of a word. Bytes of code and tables mix the cases at random.
  var lower = 0
  var upper = 0
  for i, character in text:
    let startOfWord = i == 0 or not text[i - 1].isAlpha
    if character.isLower:
      inc lower
    elif character.isUpper and not startOfWord:
      inc upper
  lower == 0 or upper == 0

const
  vowels = "aeiouy"
  enoughDifferent = 10
    ## A stretch with this many different characters has enough, however
    ## long it is.

proc likeWords(text: seq[Rune]): bool =
  ## Whether the letters read like words (issue 0112): a fifth of them
  ## vowels, a vowel in every word of four letters or more and in those of
  ## two or three unless a word has five (an abbreviation: "cbm 64
  ## assembler"), no word
  ## starting with a doubled consonant, no punctuation
  ## inside a word but `'-.,/:`, no four vowels in a row, no four consonants
  ## but around an s, n or t or with an h ("strengths", "kunst",
  ## "highscore"), a `q` before a `u`, a
  ## `j` before a vowel (or after a consonant and an `i`, as in Dutch), and
  ## no short run of
  ## letters repeated right after itself. Small numbers read as screen
  ## codes break these ("davdav", "da£bia", "eebqjj", "aotfdf").
  var letters = 0
  var vowelCount = 0
  var wordLength = 0
  var wordVowels = 0
  var shortWithoutVowel = 0
  var long = 0
  for i in 0 .. text.len:
    let character = if i < text.len: text[i] else: Rune(ord(' '))
    if character.isAlpha:
      inc letters
      inc wordLength
      if character.toLower.int < 128 and char(character.toLower.int) in vowels:
        inc vowelCount
        inc wordVowels
    else:
      if wordLength >= 4 and wordVowels == 0:
        return false
      if wordLength >= 2 and wordVowels == 0:
        inc shortWithoutVowel
      if wordLength >= 5:
        inc long
      wordLength = 0
      wordVowels = 0
  if vowelCount * 5 < letters or shortWithoutVowel > 0 and long == 0:
    return false
  for i in 1 ..< text.len - 1:
    if text[i - 1].isAlpha and text[i + 1].isAlpha and not text[i].isAlpha and not text[i].isWhiteSpace and
        text[i] notin [Rune(ord('\'')), Rune(ord('-')), Rune(ord('.')), Rune(ord(',')), Rune(ord('/')), Rune(ord(':'))]:
      return false
  let lower = text.mapIt(it.toLower)
  proc isVowel(i: int): bool =
    lower[i].int < 128 and char(lower[i].int) in vowels
  proc letterAt(i: int, letter: char): bool =
    i >= 0 and i < lower.len and lower[i] == Rune(ord(letter))
  var vowelRun = 0
  var consonantRun = 0
  for i in 0 ..< lower.len:
    if not lower[i].isAlpha:
      vowelRun = 0
      consonantRun = 0
      continue
    if isVowel(i):
      inc vowelRun
      consonantRun = 0
    else:
      inc consonantRun
      vowelRun = 0
    if vowelRun >= 4 or consonantRun >= 4 and lower[i].int < 128 and lower[i - 3].int < 128 and
        not (letterAt(i - 3, 's') or letterAt(i - 3, 'n') or letterAt(i, 's') or letterAt(i, 't') or
        (i - 3 .. i).anyIt(letterAt(it, 'h'))):
      return false
    if letterAt(i, 'q') and not letterAt(i + 1, 'u'):
      return false
    let dutch = letterAt(i - 1, 'i') and i >= 2 and lower[i - 2].isAlpha and not isVowel(i - 2)
    if letterAt(i, 'j') and not dutch and i + 1 < lower.len and lower[i + 1].isAlpha and not isVowel(i + 1):
      return false
    if consonantRun == 2 and (i < 2 or not lower[i - 2].isAlpha) and lower[i] == lower[i - 1]:
      return false
  for unit in 3 .. 5:
    for i in 0 .. lower.len - 2 * unit:
      let part = lower[i ..< i + unit]
      if part.allIt(it.isAlpha) and part == lower[i + unit ..< i + 2 * unit]:
        return false
  true

proc text(memory: seq[int], first, last: int, bounds: (int, int), minimum: int, kind: string,
    decode: Decoder): string =
  ## The line for the stretch, or "" when it isn't text.
  var start = first
  var finish = last
  var trimmedEnd = false
  let space = Rune(ord(' '))
  while start < finish and character(memory, start, decode) == space:
    inc start
  while finish > start and character(memory, finish - 1, decode) == space:
    dec finish
    trimmedEnd = true
  var text: seq[Rune]
  var characters = 0
  var letters = 0
  var different = initHashSet[Rune]()
  for address in start ..< finish:
    let character = character(memory, address, decode)
    text.add character
    if character != space:
      inc characters
      different.incl character
    if character.isAlpha:
      inc letters
  if characters < minimum or letters * 2 < characters or different.len * 2 < min(characters, 2 * enoughDifferent) or
      not oneCase(text) or not likeWords(text):
    return ""
  let quoted = "\"" & $text & "\""
  if not trimmedEnd and finish < bounds[1] and (memory[finish] == 0x00 or memory[finish] == 0xff):
    return asHexWord(start) & " " & kind & "[until " & asHexByte(memory[finish]) & "]  " & quoted
  if start > bounds[0] and memory[start - 1] == finish - start:
    return asHexWord(start - 1) & " " & kind & "[lengthbyte]  " & quoted
  asHexWord(start) & "-$" & hexDigits(finish, 4) & " " & kind & "  " & quoted

proc findText(memory: seq[int], bounds: (int, int), minimum: int, kind: string, decode: Decoder,
    lines: var seq[string]) =
  var at = bounds[0]
  while at < bounds[1]:
    var finish = at
    while finish < bounds[1] and character(memory, finish, decode) != noCharacter:
      inc finish
    if finish > at:
      # Three spaces in a row end a text: a screen line padded with spaces
      # holds separate texts, and the bytes before the padding may not be
      # text at all.
      var piece = at
      var spaces = 0
      for address in at .. finish:
        if address < finish and character(memory, address, decode) == Rune(ord(' ')):
          inc spaces
          continue
        if address == finish or spaces >= 3:
          let line = text(memory, piece, address, bounds, minimum, kind, decode)
          if line.len > 0:
            lines.add line
          piece = address
        spaces = 0
      at = finish
    else:
      inc at

proc strings*(file: string, image: ImageFile, ranges: seq[(int, int)], minimum: int): seq[string] =
  ## No ranges is all of memory.
  if minimum < 1:
    raise newException(ArgumentError, "Not a minimum length: " & $minimum)
  let memory = readMemoryImage(file, image)
  var parts: seq[seq[string]]
  for bounds in wholeMemory(ranges):
    var lines: seq[string]
    findText(memory, bounds, minimum, "ascii", petsciiCharacter, lines)
    findText(memory, bounds, minimum, "screencode", screenCodeCharacter, lines)
    lines.sort()
    parts.add lines
  joinRanges(parts)

# Running one of them.

proc takeOption(arguments: var seq[string], keyword: string): string =
  ## Removes "<keyword> <value>" from the end of the arguments, and returns
  ## the value, or "" when they don't end that way.
  let size = arguments.len
  if size < 2 or arguments[size - 2] != keyword:
    return ""
  result = arguments[size - 1]
  arguments.setLen(size - 2)

proc takeImage*(file: string, arguments: var seq[string]): ImageFile =
  ## The file with the "bank", "at", "from" and "size" options that come
  ## first in the arguments, as on a .flo file's deflower line (issue 0117);
  ## removes them from the arguments.
  result = imageFile(extractFilename(file))
  while arguments.len >= 2 and arguments[0] in ["bank", "at", "from", "size"]:
    var value: int
    try:
      value = number(arguments[1])
    except ValueError:
      raise newException(ArgumentError, "Not a number for " & arguments[0] & ": " & arguments[1])
    case arguments[0]
    of "bank": result.bank = value
    of "at": result.address = value
    of "from": result.offset = value
    else: result.size = value
    arguments = arguments[2 .. ^1]

proc minimumLength(text: string): int =
  try:
    number(text)
  except ValueError:
    raise newException(ArgumentError, "Not a minimum length: " & text)

proc lookAt(flag, file: string, arguments: seq[string]): seq[string] =
  var rest = arguments
  let image = takeImage(file, rest)
  case flag
  of "--dump":
    if rest == @["vic"] and image.name.isSnapshot:
      return dumpRegisters(file)
    if rest == @["colour"] and image.name.isSnapshot:
      return dumpColourRam(file)
    let ranges = ranges(rest)
    if ranges.len > 0:
      return dump(file, image, ranges)
  of "--info":
    if arguments.len == 0:
      if not image.name.isSnapshot:
        raise newException(ArgumentError, "--info takes a .vsf snapshot: " & extractFilename(file))
      return info(file)
  of "--find":
    let inAt = rest.find("in")
    let pattern = if inAt < 0: rest else: rest[0 ..< inAt]
    let ranges = if inAt < 0: @[] else: ranges(rest[inAt + 1 .. ^1])
    if pattern.len > 0 and (inAt < 0 or ranges.len > 0):
      return find(file, image, pattern, ranges)
  of "--strings":
    let minimum = takeOption(rest, "min")
    return strings(file, image, ranges(rest),
        if minimum.len == 0: minCharacters else: minimumLength(minimum))
  else:
    discard
  raise newException(ArgumentError, "Wrong arguments for " & flag & ": " & arguments.join(" "))

proc look*(flag, file: string, arguments: seq[string]): seq[string] =
  ## Runs a tool that looks at an input file without a .flo file: `--dump`,
  ## `--find`, `--info` or `--strings`, with the arguments after the file. Bad
  ## arguments and a file that can't be read raise an ArgumentError.
  try:
    lookAt(flag, file, arguments)
  except StateError as e:
    raise newException(ArgumentError, e.msg)
