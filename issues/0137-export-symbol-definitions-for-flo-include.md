---
title: Export labels and definitions as reusable .flo includes
status: open
priority: medium
labels: enhancement
---

Deflower supports `include <file.flo>` (via [0078](0078-include-shared-flo-definitions.md)), which reads another `.flo` file's definitions as weak lines that fill in uncovered memory.

In large multi-component projects (like an RPG with a resident engine and 50+ overlays), the resident engine's labels (routines, tables, zero page pointers, I/O registers) need to be shared across every overlay `.flo` file.

Today, there is no automated way to extract the labeled definitions from a working `.flo` file to create a shared include file. Users must manually copy lines or maintain duplicated lists of labels across dozens of `.flo` files. If a routine is renamed or newly discovered in the main snapshot, every other `.flo` file has to be manually updated.

## Proposal

Add a command or export option to generate a clean includeable `.flo` file containing all non-local labels and area definitions from an existing `.flo` or analysed Subject:

```sh
deflower --export-symbols poolrad.flo [out/resident_symbols.flo]
```

Or a directive inside the `.flo` file:
```flo
export symbols resident_symbols.flo
```

The exported file contains:
- All labels and data types defined on the resident image.
- Formatted as clean `.flo` lines suitable for `include resident_symbols.flo`.
- Marked or usable weakly so that including files can override specific definitions if needed.

Done when:
- A command or directive can export the symbols of an analysed run to a `.flo` include file.
- The exported `.flo` file can be included by other `.flo` files without warnings.
