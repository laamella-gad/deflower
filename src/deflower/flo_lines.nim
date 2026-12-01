## A `.flo` file's runs and annotation lines as parsed (issue 0192), before
## they are applied to a Subject (`annotator`).

import loaders, subject

type
  LineType* = enum
    ## The kind of a `.flo` annotation line: a data type, code, or no type.
    ltScreencode, ltAscii, ltByte, ltCode, ltWord, ltLong, ltDword, ltAddr, ltRta,
    ltSbyte, ltSword, ltSlong, ltSdword,
    ltUnknown
      ## The default when a line has no explicit type keyword (issue 0031) - a
      ## placeholder for memory that isn't understood yet, printed as plain
      ## bytes but freely narrowable by any later, more specific annotation.

  Annotation* = object
    ## One annotation line of a `.flo` file, as parsed: what to mark at
    ## which address. Applied to memory by `annotate`.
    address*: int
    addressEnd*: int
      ## The (exclusive) end of a memory range like "$2800-$2ff9", or -1
      ## when the line gives a single address.
    lineType*: LineType
    virtual*: bool
    amount*: int
      ## The number of elements: an array size like "byte[8]" or
      ## "byte[40*21]". Ignored when addressEnd is given.
    sized*: bool
      ## True when the line gives a size: a number, `until` or `lengthbyte`.
    name*: string
      ## Empty when the line has no label.
    comment*: seq[string]
      ## The standalone comment lines right above this line, if any.
    origin*: Origin
      ## The file's own line, or an included file's (issue 0078), which is
      ## weak (`wins`).
    exportFile*: string
      ## The file this line's memory is exported to, like "font.bin" (issue
      ## 0022), or empty.
    terminator*: int
      ## For a size like "char[until $ff]" (issue 0068): the value of the
      ## last element. -1 for a fixed size.
    lengthByte*: bool
      ## For a size like "char[lengthbyte]" (issue 0094): a length byte,
      ## then that many elements.
    hasParameters*: bool
    parameters*: seq[Parameter]
      ## A code line's parameter list (issue 0068), when it has one.
    noReturn*: bool
      ## True for a code line marked "noreturn" (issue 0068).
    banked*: bool
      ## True for a "banked" line (issue 0102): a flow target in memory
      ## banked in over the RAM, named but not traced.
    refers*: bool
      ## True for a "refers" line (issue 0152): the name the operand of the
      ## instruction at the address refers to.

  DeflowerRun* = ref object
    ## One 'deflower <file>' line of a `.flo` file and the annotation lines
    ## that follow it, up to the next 'deflower' line (issue 0010).
    image*: ImageFile
      ## The memory image to load.
    loads*: seq[ImageFile]
      ## The files its 'load' lines load on top of it, in order.
    annotations*: seq[Annotation]

func dataType*(lineType: LineType): DataType =
  ## The data type of a data line; code has none.
  case lineType
  of ltScreencode: dtScreencode
  of ltAscii: dtAscii
  of ltByte: dtByte
  of ltWord: dtWord
  of ltLong: dtLong
  of ltDword: dtDword
  of ltAddr: dtAddr
  of ltRta: dtRta
  of ltSbyte: dtSbyte
  of ltSword: dtSword
  of ltSlong: dtSlong
  of ltSdword: dtSdword
  of ltUnknown: dtUnknown
  of ltCode: raise newException(Defect, "code has no data type")
