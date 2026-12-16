---
title: --strings finds many false strings in data separated by zeroes
status: done
labels: enhancement
---

`--strings bigmac.vsf '$4d85-$66a0'` lists dozens of candidates in the level data:

```
$4e23 screencode[until $00]  "rdavdav"
$4e2b screencode[until $00]  "hdbfdbf"
$4e3d screencode[until $00]  "da da£bia"
$4e47 screencode[until $00]  "aet'gagp%gd"
...
```

The data is small numbers (`$01`-`$1a` are letters as screen codes) separated by `$00`, so nearly every record ends in a terminator and reads as a short word. The filters (6 letters, half different, one case) don't catch it, because the screen codes for small numbers are exactly the lowercase letters.

Ideas:
- **Words.** Real text has spaces between words of a few letters, and vowels; `rdavdav` and `hdbfdbf` have neither. A stretch of 6 or more letters without a space or a vowel is unlikely.
- **Density.** When most of a range comes out as candidates, it is data; report the range once (`$4e1f-$5d00: mostly small values, likely not text`) instead of each candidate.
- **Repeats.** `davdav`, `dbfdbf`: repeating short patterns are data.

Done when: `--strings` on `bigmac`'s `$4d85-$66a0` lists no candidates there, while the real texts (`$0ec0`, `$1026`, `$6810`, `$6875`) still show up on a run over the whole file.

## Closing note

`look.likeWords` checks that the letters read like words: a fifth of them vowels, a vowel in every word (short
vowelless abbreviations only next to a word of five letters, "cbm 64 assembler"), no punctuation inside a word but
`'-.,/:`, no four vowels or four consonants in a row (but around an s, n or t or with an h: "strengths",
"highscore"), no word starting with a doubled consonant, `q` before `u`, `j` before a vowel (or Dutch `ij`), and no
run of 3-5 letters repeated right after itself. The "half different" rule caps at 10 different characters, so a long
real text passes, and three spaces end a stretch, so a padded screen line gives its texts one by one.

bigmac's `$4d85-$66a0` now lists nothing, and `$0ec0`, `$1026`, `$6810` and `$6875` all show up (before, only
`$6875`'s part did). Over all test resources the noise dropped (bigmac 149 to 30 lines, 3dgolf_snap 321 to about
110) while real texts were gained ("zwark (c) 1982 robert wentworth", the BASIC screen in the snapshots). Lost: the
alphabet tables ("abcdefgh..."), which aren't words. New snippet `strings/level-data.txt`; `length-byte.txt` uses a
tiny `tests/resources/strings/lengthbyte.prg`, as no real resource has a length-prefixed text that passes.

