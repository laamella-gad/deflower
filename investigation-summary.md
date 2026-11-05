# Investigation Summary: Issue 0134 "Other Todo"

## What Was Investigated
The secondary item from issue 0134: **"Other cartridge formats should be supported too: https://blog.worldofjani.com/?p=879"**

## Cartridge Formats Identified (from blog post)

### 1. EasyFlash Cartridges
- **Capacity**: Up to 1 MB across 64 × 16KB banks
- **Bank switching**: Via I/O registers at $DE00
- **CHIP packet format**: Same 16-byte structure as .crt (CHIP, length, type, bank, address, size)
- **Key quote**: "it however only sees 16K of the 1MB at a time"

### 2. Ocean Cartridges
- **Variations**: At least 3 different designs
- **Bank switching**: D0-D3 lines select 16% of 8K banks = 128KB total
- **Example**: "D0, D1, D2, D3 in binary% 0000- 1111 = 16%; 16X8kbyte = 128kbyte"

### 3. Multicart64 / Prophet64 / Ultracart128
- **Multicart64**: 64×8 or 64×16 KB? 512 KB, or 1 MB
- **Prophet64**: 256 KB (27C020)
- **Ultracart128**: 128 KB

### 4. Larger Cartridges (64KB, 256KB, 1MB+)
- **Principle**: "The C64 can only see MAX 16K of 'cartridge memory' at a time. Therefore accessing more memory is done by changing memory banks."
- **Bank switching**: Programmatically via I/O registers (e.g., LDA #bank, STA $DE00)

## Current Deflower .crt Support (from primary TODO)

Already fully implemented:
- ✅ `readCrt()` - parses CRT header + CHIP packets
- ✅ `crtBytes()` - extracts bank payloads without container headers
- ✅ `imageBytes()` - routes .crt to `crtBytes()`
- ✅ `loadImage()` - loads .crt into subject memory
- ✅ `bank <n>` option for bank selection
- ✅ `at <address>` option for load address override

## What "Other Formats" Support Would Require

### Challenges:
1. **Programmable bank switching**: EasyFlash/Ocean use I/O registers ($DE00) to select banks, not fixed ROML/ROMH mapping
2. **Multiple bank payloads**: Need to model bank-switching sequence for disassembly
3. **Different bank numbering**: EasyFlash uses banks 0-63; Ocean uses binary-select lines

### Possible Approach:
Extend existing `readCrt()` / `crtBytes()` to handle EasyFlash-style CHIP packets (same 16-byte structure: CHIP, packet length, chip type, bank number, load address, ROM size). This would at least allow loading EasyFlash .crt images, even if full bank-switching emulation isn't modeled yet.

### Priority:
- **Low**: Primary .crt support is complete and working
- **Medium**: EasyFlash support could be added by extending existing CHIP packet parser (same structure)
- **High effort**: Full bank-switching emulation for Ocean/Multicart64 formats

## Files Created
1. `investigate-other-cartridge-formats.md` - Detailed investigation
2. `evaluation-0134.md` - ROML/ROMH terminology evaluation
3. `evaluation-summary.md` - Concise summary
4. `evaluation-final.md` - Final wrap-up