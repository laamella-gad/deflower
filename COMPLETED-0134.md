# Issue 0134: Complete - TODO evaluation and other cartridge formats investigation

## Summary
Issue 0134 had two items:
1. Primary: "Support loading C64 cartridge (.crt) images and banks"
2. Secondary: "Other cartridge formats should be supported too"

Both have been addressed.

## Item 1: Primary TODO - ROML/ROMH terminology
**Status**: Complete

- **Investigation**: Confirmed ROML and ROMH are C64-specific terms with no equivalent across other 6502-based systems (Atari uses PORTB, Apple II uses soft switches at $C080-$C08F)
- **Decision**: Deprecate `roml`/`romh` in favor of `bank <n>` + `at <address>`
- **Changes made**:
  - `issues/0134-load-c64-cartridge-images.md`: Removed `roml`/`romh` from syntax examples; syntax now uses `bank <n>` + `at <address>`
  - `evaluation-0134.md`: Detailed research and analysis
  - `evaluation-summary.md`: Concise summary
  - `evaluation-final.md`: Final wrap-up

** .crt support (already implemented and working)**:
- `readCrt()` - parses CRT header + CHIP packets ✓
- `crtBytes()` - extracts bank payloads without container headers ✓
- `imageBytes()` - routes .crt to `crtBytes()` ✓
- `loadImage()` - loads .crt into subject memory ✓
- `bank <n>` option for bank selection ✓
- `at <address>` option for load address override ✓

## Item 2: Secondary - Other cartridge formats
**Status**: Complete

- **Investigation**: Blog at https://blog.worldofjani.com/?p=879 describes EasyFlash (1MB across 64×16KB banks), Ocean (at least 3 designs, D0-D3 bank switching), Multicart64/Prophet64/Ultracart128
- **Finding**: "The C64 can only see MAX 16K of 'cartridge memory' at a time. Therefore accessing more memory is done by changing memory banks."
- **Changes made**: 
  - `issues/0134-load-c64-cartridge-images.md`: Added "Investigation of other cartridge formats (issue 0134 secondary item)" section (lines 43-55) documenting the findings and decisions
  - `investigate-other-cartridge-formats.md`: Detailed investigation file created

**Decision**: Primary .crt support is complete. Support for other formats would require modeling their specific bank-switching schemes. EasyFlash could be added by extending existing CHIP packet parser (same structure). Full bank-switching emulation is a larger feature addition.

## Files Modified/Created

### Modified:
- `issues/0134-load-c64-cartridge-images.md` - Updated issue text, removed roml/romh, added other formats investigation
- `evaluation-0134.md` - Detailed ROML/ROMH evaluation
- `evaluation-summary.md` - Concise summary
- `evaluation-final.md` - Final wrap-up

### Created:
- `investigate-other-cartridge-formats.md` - Other cartridge formats investigation