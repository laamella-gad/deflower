# Evaluation of TODO in Issue 0134: "ROML and ROMH are C64 specific terms"

## Summary
The TODO asks to investigate whether 6502-based computers use similar memory banking schemes to the C64's ROML/ROMH, and if the terminology should be replaced with something more generic.

## Research Findings

### C64 Memory Banking (Current Deflower Terminology)
- **ROML**: 8KB mapped into $8000-$9FFF
- **ROMH**: 8KB mapped into $A000-$BFFF or $E000-$FFFF
- Controlled via PLA latch bits (LORAM, HIRAM) and expansion port lines (GAME, EXROM)
- C64 can only see max 16KB of cartridge memory at a time
- Larger cartridges (EasyFlash, Ocean, etc.) use bank switching via I/O registers at $DE00
- 32 possible modes from combinations of 5 control bits, but only 14 are actually used

### Other 6502-Based Systems

**Atari 8-bit:**
- Cartridge occupies 16KB between $8000-$BFFF
- Divided into 16×8KB banks
- Bank switching via PORTB register
- 130XE has Enhanced Cartridge Interface (ECI)

**Apple II / Apple IIe:**
- Bank switching via soft switches at $C080-$C08F
- Apple IIe extended 80-column RAM card has "alternate bank" scheme
- ProDOS and DOS have their own bank switching schemes

**General 6502 Bank Switching:**
- All 6502 systems need bank switching because the 6502 has a 16-bit address space (64KB max)
- Common bank sizes: 8KB or 16KB
- Bank selected via I/O registers; the mapped address range is fixed per system
- No universal "ROML/ROMH" terminology across 6502 systems

### Key Observation
The C64's ROML/ROMH scheme is **C64-specific**, using the PLA latch bits and expansion port lines (GAME/EXROM). Other 6502 systems use entirely different bank switching mechanisms with different I/O registers, bank sizes, and address mappings.

## TODO Evaluation

The investigation confirms: **6502-based computers do NOT do things similarly to C64's ROML/ROMH.** There is no common terminology or scheme across the 6502 ecosystem.

### Possible Approaches

#### Option 1: Deprecate `roml`/`romh`, rely on `bank` + `at`
- Keep `bank <n>` for bank selection
- Remove `roml`/`romh` options
- Users specify `at <address>` to set the load address
- **Pros**: Simplifies code, avoids C64-specific assumptions
- **Cons**: Loses the convenience of `roml`/`romh` shortcuts

#### Option 2: Replace with generic `chip <type>`
- Replace `ctRoml`/`ctRomh` with a more generic enum
- But defining "types" that work across all 6502 systems is difficult
- **Pros**: Maintains some structure
- **Cons**: Still system-specific, requires defining new types

#### Option 3: Keep `roml`/`romh` but document as C64-specific
- Minimal code changes
- Update docs to note these are C64-specific
- **Pros**: Backward compatible, no breaking changes
- **Cons**: Doesn't address the TODO's core concern

#### Option 4: Use `segment` option (generic)
- Add `segment lower` / `segment upper` instead of `roml`/`romh`
- But this still assumes 16KB bank layout
- **Pros**: slightly more generic than roml/romh
- **Cons**: Still C64-centric

## Recommendation

**Best approach: Option 1** - Deprecate `roml`/`romh` and rely on `bank <n>` + `at <address>`.

Rationale:
1. The `bank <n>` option already exists and is the primary mechanism for selecting which bank to load
2. The `at <address>` option can override the load address, making `roml`/`romh` redundant
3. Other 6502 systems use different banking schemes, so a C64-specific terminology doesn't generalize well
4. The code already handles the case where `image.address` overrides the load address (line 158 in loaders.nim: `let address = if image.address == -1: selectedAddress else: image.address`)

### Changes Required (if Option 1 chosen)

1. **`src/deflower/subject.nim`**: Remove `ctRoml` and `ctRomh` from `ChipKind` enum, keep only `ctDefault`
2. **`src/deflower/loaders.nim`**: 
   - Remove the `ctRoml`/`ctRomh` case statements in `crtBytes`
   - Simplify to use `at` address directly
   - Update `imageProblem` error messages
3. **`src/deflower/flo/flo_lexer.nim`**: Remove `tkRoml` and `tkRomh` token kinds
4. **`src/deflower/flo/flo.ldb`**: Remove `'roml' | 'romh'` from grammar
5. **`src/deflower/flo_reader.nim`**: Remove `tkRoml`/`tkRomh` parsing in `readImage`
6. **`src/deflower/initializer.nim`**: Remove `roml`/`romh` help text output
7. **`src/deflower/help.txt`**: Update documentation
8. **`issues/0134-load-c64-cartridge-images.md`**: Update TODO status and document the change

### Alternative: Minimal Change
If the goal is just to evaluate/investigate without code changes, the finding is simply: **ROML/ROMH are C64-specific terms with no equivalent across other 6502 systems**. The TODO can be marked as "researched, no changes needed" or "deferred until generic cartridge support is implemented."

## Related Items from Issue 0134
- Line 47: "Other cartridge formats should be supported too" - The blog references various formats (EasyFlash, Ocean, Magic Desk, Prophet64, Multicart64) that all use different bank switching schemes, reinforcing that there's no universal 6502 cartridge format.