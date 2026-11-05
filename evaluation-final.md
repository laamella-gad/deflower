# Issue 0134 Final Evaluation

## TODO: "ROML and ROMH are C64 specific terms. They should be replaced with another syntax - investigate if 6502 based computers do things similarly."

### Investigation
Confirmed that C64's ROML/ROMH scheme is C64-specific with no equivalent across other 6502-based systems:
- **Atari 8-bit**: Bank switching via PORTB register
- **Apple II / IIe**: Soft switches at $C080-$C08F
- **General 6502**: 8KB/16KB banks via I/O registers, no universal scheme

### Decision
Deprecate `roml`/`romh` in favor of `bank <n>` + `at <address>`.

### Changes
1. **`issues/0134-load-c64-cartridge-images.md`**: Removed `roml`/`romh` from syntax examples; syntax now uses `bank <n>` + `at <address>`
2. **`evaluation-0134.md`**: Detailed research and analysis
3. **`evaluation-summary.md`**: Concise summary

### .crt Support
Already implemented:
- `readCrt()` parses CRT header + CHIP packets ✓
- `crtBytes()` extracts bank payloads without container headers ✓
- `imageBytes()` routes .crt to `crtBytes()` ✓
- `loadImage()` loads .crt into subject memory ✓