---
title: Naming a branch target in the .flo file makes it a routine label and splits the cross-references
status: done
labels: enhancement
---

Since [0084](0084-local-labels.md) an auto label on a branch target is local, and the cross-references name a referrer by its routine. A label given in the `.flo` file is always a routine label, though (0084: "Naming a branch target in the .flo file therefore makes it a routine label"). When every `lXXXX` gets a name, the cross-references then name the nearest branch target instead of the routine:

```
; called by: view_stats_equip_label_loop, view_items_next, view_spells_wait_page, view_spells_done
view_wait_key:
```

All four callers are in `view_member` (The Magic Candle, `~/dev/magic_candle/re/engine/su1b.flo`, `$ac26-$af2a`). The same in `su1a.flo` (`$9d26 draw_menu_item_done`, `draw_menu_skip5`: `jumped to by: draw_menu_skip9`). The output no longer shows where a routine ends either, since every named target looks like a routine entry. So naming the targets makes the listing worse than leaving `lXXXX`; the Magic Candle annotation left most of them unnamed for that reason.

This is the "Renaming in the .flo file" question of [0091](0091-name-local-labels-by-role.md), which can come first, independent of the role names.

## Decided (2026-11-29)

- A leading `_` marks a `.flo` label local (`$acb6 code _attr_loop`), printed as 64tass's cheap local `_attr_loop`. No `local` word.
- An instruction in another routine that refers to a local `.flo` label is an error: the label isn't local after all.

Done when:
- A `.flo` label can be marked local to the routine its address is in: a leading `_` (`$acb6 code _attr_loop`, printed as a 64tass `_attr_loop`), or a `local` word on the line.
- A local label doesn't count as a routine for the cross-references and the map's routine splits; the same local name can be used again in another routine.
- A reference from another routine to a local `.flo` label is an error or a warning (64tass couldn't resolve it).
- Snippet test.

## Closing note

A `.flo` label starting with `_` is local (`Label.local`, set in `annotate`) and prints as a 64tass cheap local label. `cross_references.referrerAddress` and the map already skip local labels, so the referrers keep their routine's name and the map doesn't split there; `reportDuplicateLabels` skips `_` names. The scope is 64tass's: from the last printed `label:` without `_` (an automatic `lXXXX` too) to the next one. `result_writer.localLabelErrors` does a trial write to collect those labels (`scopeStarts`) and reports an operand, `.addr` or `.rta` referring to a local label from outside its scope, and a local name defined twice in one scope; `runner.analyse` adds them to the errors. `addCallTarget` no longer turns a `.flo` local label into an auto one. mpu6502's assembler scopes `_` names the same way (`SourceParser.scope`). Snippets `short/local-labels.txt` and `short/invalid/local-label-scope.txt`.
