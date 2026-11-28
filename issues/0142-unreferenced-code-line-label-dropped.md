---
title: A code line's label and comments are dropped when nothing refers to the address
status: done
labels: bug
---

A `code` line with a label, on code no instruction jumps to or calls, gets neither its label nor its comment lines in the output. The instructions are there, but they print without a label and run on from the routine before. Seen in included `.flo` files (The Magic Candle engine, `~/dev/magic_candle/re/engine/engine.flo`, which includes one file per module); check whether a top-level file behaves the same.

`su2.flo`:

```
; Unused: set the facing ($412e) to 0, 1, 2 or 3. ...
$e3bf code set_facing_0
$e3c3 code set_facing_1
```

prints

```
lE3BC:
		lda #$fe
		rts

		lda #$00
		beq set_facing_store
```

with no `set_facing_0:` and no comment. The same for jump table slots nothing calls: `su0.flo` `$0800 code jt_dead_9700`, `$081e code jt_print_number_blank0`, `$084e code jt_item_sub`; `su2.flo` `$e009 code jt_su5_45b2`, `$e093 code jt_choose_item` (with its comment `; Second table.`), `$ee5b code unused_print_gold`, `$f182 code set_kernal_file_params`.

It also breaks the cross-references: a referrer is named by the nearest *printed* routine label, so `jmp $45b2` in the unlabelled slot `$e009` is listed as `jumped to by: jt_clear_menu_items` (the slot at `$e006`), and `nothing_e5a2` shows `jumped to by: jt_check_member_dead` instead of `jt_nothing_e5a2` (`$e0df`).

The README says included labels "on memory no area covers" print only when referenced; these labels are on the code their own line covers.

Done when:
- A label (and its comments) on a `code` or data line prints whether referenced or not, in an included file as in the top-level one. Only labels on memory no area covers (I/O, zero page, other programs' memory) stay referenced-only.
- Cross-references name the referrer by that label.
- A snippet test with an included file and an unreferenced code line.

## Closing note

Only included code lines lost their labels: `dropUnusedIncludes` dropped every included label no operand prints unless it sat on included non-virtual data, and traced code is never an included area. A top-level file's code lines were fine. A code line's label is now marked (`Label.codeLine`), and `dropUnusedIncludes` keeps it, with its comment, where the address is traced code. Since the label now prints, the cross-references name the code after it. A plain included label (no type) on traced code still prints only when referenced, as it may name what is there at another time. Snippet `short/include-unreferenced-code.txt`.
