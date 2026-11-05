# Issue 0134 TODO Evaluation Summary

## Investigation: "ROML and ROMH are C64 specific terms. They should be replaced with another syntax - investigate if 6502 based computers do things similarly."

### Research Conducted
- Researched C64 memory banking scheme (PLA latch bits, GAME/EXROM lines)
- Examined other 6502 systems: Atari 8-bit, Apple II / IIe
- Reviewed C64-wiki bank switching mode table (32 modes, 14 actual configurations)
- Checked blog references for other cartridge formats (EasyFlash, Ocean, Magic Desk, etc.)

### Key Finding
**C64's ROML/ROMH scheme is C64-specific.** No other 6502-based computer uses equivalent terminology:
- **Atari 8-bit**: Bank switching via PORTB, 16KB cart at $8000-$BFFF, 16×8KB banks
- **Apple II / IIe**: Bank switching via soft switches at $C080-$C08F
- **General 6502**: 8KB or 16KB banks via I/O registers, no universal scheme

The C64 can only see max 16KB of cartridge memory at a time; larger cartridges use I/O-register bank switching (e.g., EasyFlash at $DE00).

### Decision
**Deprecate `roml`/`romh` options** in favor of `bank <n>` + `at <address>`.

Rationale:
1. `bank <n>` already exists as the primary bank-selection mechanism
2. `at <address>` can override the load address, making `roml`/`romh` redundant
3. Other 6502 systems use different banking schemes; C64-specific terms don't generalize
4. Code already handles address overriding (loaders.nim:158)

### Files Already Supporting .crt (from original proposal)
✓ `readCrt()` - parses CRT header and CHIP packets  
✓ `crtBytes()` - extracts bank payloads without container headers  
✓ `imageBytes()` - routes .crt to `crtBytes()`  
✓ `imageProblem()` - validates .crt options  
✓ `loadImage()` - loads .crt into subject memory  

### Test Files Using roml/romh (would need updating if change implemented)
- `tests/snippets/short/loadcrt.txt` - `deflower game.crt bank 0 roml`, `load game.crt bank 0 romh`
- `tests/snippets/dump/crt.txt` - documents `--dump works on a .crt with bank and roml/romh options`

### Updated Issue 0134
The TODO has been updated in `issues/0134-load-c64-cartridge-images.md` to reflect the investigation findings and decision.