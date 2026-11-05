# Investigation: Other Cartridge Formats (Issue 0134 - secondary item)

## Original Issue Reference
From issue 0134: "Other cartridge formats should be supported too: https://blog.worldofjani.com/?p=879"

This was a secondary item after the primary .crt support. The blog post discusses several cartridge formats beyond the basic .crt format already implemented.

## Cartridge Formats Discussed in Blog

### 1. EasyFlash Cartridges
- **Capacity**: Up to 1 MB across 64 × 16KB banks
- **Bank switching**: Programmable via I/O registers (typically at $DE00)
- **CHIP packet format**: 64-byte cartridge header + 16-byte CHIP packets (length, chip type, bank number, load address, ROM size)
- **Key insight**: "it however only sees 16K of the 1MB at a time" - bank switching is required to access different banks
- **Comment from blog**: "You could use a cartridge with several 8K-banks being switched in while copying the data"

### 2. Ocean Cartridges
- **Variations**: At least 3 different designs identified
- **Bank switching**: D0-D3 lines in binary %0000-1111 select 16% of 8K banks = 128KB total
- **Example**: "D0, D1, D2, D3 in binary% 0000- 1111 = 16%; 16X8kbyte = 128kbyte"
- **Comment**: "There are several variations of the Ocean carts, I have traced some of them."

### 3. Magic Desk Images
- **Mentioned** in original issue 0134 proposal
- **Reference**: "Magic Desk images" listed as a cartridge type
- **Status**: Not detailed in blog comments

### 4. Multicart64 / Prophet64 / Ultracart128
- **Multicart64**: 64×8 or 64×16 KB? 512 KB, or 1 MB
- **Prophet64**: 27C020 (256 KB)
- **Ultracart128**: 128 KB
- **Bank switching**: Requines logic chips (74LS273, 74LS139) or programmable logic

### 5. Larger Cartridges (64KB, 256KB, 1MB+)
- **Key principle**: "The C64 can only see MAX 16K of 'cartridge memory' at a time. Therefore accessing more memory is done by changing memory banks."
- **Bank switching done programmatically**: "LDA #bank, STA $DE00"
- **Examples**: Action Replay 6, SuperCPU 128KB, RAMLink 64KB ROM, IDE64 128KB ROM

## Current Deflower .crt Support (from issue 0134)

Already implemented:
- ✅ `readCrt()` - parses CRT header and CHIP packets
- ✅ `crtBytes()` - extracts bank payloads without container headers
- ✅ `imageBytes()` - routes .crt to `crtBytes()`
- ✅ `loadImage()` - loads .crt into subject memory
- ✅ Bank number selection via `bank <n>` option
- ✅ Load address override via `at <address>` option

## What "Other Cartridge Formats" Support Would Require

### Challenges:
1. **Programmable bank switching**: EasyFlash and Ocean cartridges don't have fixed bank mappings - the bank is selected by writing to I/O registers (e.g., $DE00). The deflower would need to model this bank switching behavior.

2. **Multiple bank payloads**: A single .crt file might contain multiple banks that need to be switched in sequence, not just loaded one at a time.

3. **Different CHIP packet formats**: EasyFlash uses 16-byte CHIP packets with bank numbers 0-63, while other formats might use different structures.

4. **I/O register emulation**: To properly disassemble games from these cartridges, deflower would need to emulate the bank-switching I/O landscape.

### Possible Approaches:
1. **Minimal support**: Just parse the CHIP packets and extract payloads, without modeling bank switching (similar to current .crt support but for other formats).

2. **Enhanced .crt support**: Extend the existing .crt CHIP packet parsing to handle EasyFlash-style bank switching (64 banks × 16KB).

3. **Separate format support**: Add parsers for other container formats (EasyFlash specific, Ocean specific, etc.) with their own bank-switching models.

4. **Generic bank-switching model**: Create a generalized bank-switching framework that can model different cartridge bank-switching schemes.

### Blog Comment Insights:
- "You could use a cartridge with several 8K-banks being switched in while copying the data and leave the BASIC/$a000-area untouched."
- "There are multi-bank solutions available, like EasyFlash, MultiCart64 etc which gives access to several banks and you will be able to turn off the cartridge."
- "For diagnostic purposes I would use a cheaper hardware." - suggesting deflower could be used for disassembly/analysis

### Relation to the ROML/ROMH TODO:
The ROML/ROMH deprecation investigation confirmed that C64-specific terminology doesn't generalize. Similarly, the current .crt CHIP packet parsing with fixed bank numbers (0, 1, 2, etc.) is C64-centric. Other formats use different bank numbering and switching schemes.

## Recommendation

Given that:
1. The primary .crt support is already implemented and working
2. Other cartridge formats use programmable bank switching via I/O registers
3. Full support would require emulating bank-switching hardware
4. The blog suggests using dedicated hardware (EasyFlash) for these formats

**Priority**: Low to medium. The immediate .crt support is complete. Other formats could be added incrementally, starting with EasyFlash-style CHIP packet parsing (which has a similar structure to the existing .crt CHIP packets), but full bank-switching emulation would be a significant feature addition.

**Suggested next step**: Extend the `readCrt()` / `crtBytes()` functions to handle EasyFlash-style CHIP packets (which have the same 16-byte structure: CHIP, packet length, chip type, bank number, load address, ROM size), since the structure is similar. This would at least allow loading EasyFlash .crt images, even if bank switching isn't fully modeled.