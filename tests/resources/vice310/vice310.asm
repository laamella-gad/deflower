; A program to snapshot with x64sc of VICE 3.10: a bitmap at $6000 in VIC bank 1,
; a raster interrupt at line $80 and sprite 0 on, then a loop.
*=$0801
        .word (+), 10
        .null $9e, format("%d", start)
+       .word 0

start   sei
        lda #3
        sta $dd02
        lda #2
        sta $dd00
        lda #$3b
        sta $d011
        lda #$18
        sta $d018
        lda #2
        sta $d020
        lda #1
        sta $d015
        lda #$80
        sta $d012
        lda #<irq
        sta $0314
        lda #>irq
        sta $0315
        lda #$7f
        sta $dc0d
        lda #1
        sta $d01a
        cli
loop    jmp loop

irq     inc $d019
        inc $d021
        jmp $ea81
