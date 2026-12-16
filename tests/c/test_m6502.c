// Tests m6502.h's instructions (issue 0158). tests/test_m6502.nim builds it
// with gcc and runs it in oscar64's emulator; main returns the number of
// failed checks and prints the line of each.
//
// On oscar64 MEM is the real memory, so the tests keep to $c000-$c0ff, the
// zero page at $fb-$fe and the bottom of the stack page.

#define M6502_IMPLEMENTATION
#include "../../src/deflower/c/m6502.h"
#include <stdio.h>

void m6502_untranslated(m6502_word address, const char *instruction) {
    (void)address;
    (void)instruction;
}

void m6502_call(m6502_word address) {
    (void)address;
}

static int failures;

#define CHECK(condition)                                     \
    do {                                                     \
        if (!(condition)) {                                  \
            printf("line %d failed\n", __LINE__);            \
            failures++;                                      \
        }                                                    \
    } while (0)

#define FLAGS(nz, zz, cz, vz) CHECK(n == (nz) && z == (zz) && c == (cz) && v == (vz))

static void loads(void) {
    lda_imm(0x00);
    CHECK(a == 0 && z == 1 && n == 0);
    lda_imm(0x80);
    CHECK(a == 0x80 && z == 0 && n == 1);
    MEM(0xc000) = 0x7f;
    ldx_mem(0xc000);
    CHECK(x == 0x7f && z == 0 && n == 0);
    ldy_imm(0xff);
    CHECK(y == 0xff && n == 1);
    lax_mem(0xc000);
    CHECK(a == 0x7f && x == 0x7f);
    lda_imm(0x0f);
    ldx_imm(0x3c);
    sax_mem(0xc001);
    CHECK(MEM(0xc001) == 0x0c);
    sta_mem(0xc002);
    stx_mem(0xc003);
    sty_mem(0xc004);
    CHECK(MEM(0xc002) == 0x0f && MEM(0xc003) == 0x3c && MEM(0xc004) == 0xff);
}

static void transfers(void) {
    lda_imm(0x00);
    ldx_imm(0x01);
    tax();
    CHECK(x == 0 && z == 1);
    ldy_imm(0x90);
    tya();
    CHECK(a == 0x90 && n == 1);
    ldx_imm(0x00);
    m6502_byte saved = sp;
    txs();
    CHECK(sp == 0 && z == 1);
    sp = saved;
    tsx();
    CHECK(x == saved);
    lda_imm(0x05);
    tay();
    txa();
    CHECK(y == 0x05 && a == saved);
}

static void logic(void) {
    lda_imm(0xf0);
    and_imm(0x3c);
    CHECK(a == 0x30 && z == 0 && n == 0);
    ora_imm(0x81);
    CHECK(a == 0xb1 && n == 1);
    eor_imm(0xb1);
    CHECK(a == 0 && z == 1);
    MEM(0xc000) = 0xc0;
    lda_imm(0x01);
    bit_mem(0xc000);
    CHECK(a == 0x01 && z == 1 && n == 1 && v == 1);
    MEM(0xc000) = 0x41;
    bit_mem(0xc000);
    CHECK(z == 0 && n == 0 && v == 1);
}

static void binary_arithmetic(void) {
    cld();
    clc();
    lda_imm(0x50);
    adc_imm(0x50);
    CHECK(a == 0xa0);
    FLAGS(1, 0, 0, 1);
    sec();
    lda_imm(0xff);
    adc_imm(0x00);
    CHECK(a == 0x00);
    FLAGS(0, 1, 1, 0);
    clc();
    lda_imm(0xd0);
    adc_imm(0x90);
    CHECK(a == 0x60);
    FLAGS(0, 0, 1, 1);
    sec();
    lda_imm(0x50);
    sbc_imm(0xb0);
    CHECK(a == 0xa0);
    FLAGS(1, 0, 0, 1);
    sec();
    lda_imm(0x50);
    sbc_imm(0x50);
    CHECK(a == 0x00);
    FLAGS(0, 1, 1, 0);
    clc();
    lda_imm(0x50);
    sbc_imm(0x10);
    CHECK(a == 0x3f && c == 1);
}

static void decimal_arithmetic(void) {
    sed();
    clc();
    lda_imm(0x15);
    adc_imm(0x27);
    CHECK(a == 0x42 && c == 0);
    clc();
    lda_imm(0x81);
    adc_imm(0x92);
    CHECK(a == 0x73 && c == 1);
    clc();
    lda_imm(0x99);
    adc_imm(0x01);
    // The NMOS 6502 takes z from the binary sum, $9a.
    CHECK(a == 0x00 && c == 1 && z == 0);
    sec();
    lda_imm(0x42);
    sbc_imm(0x13);
    CHECK(a == 0x29 && c == 1);
    sec();
    lda_imm(0x10);
    sbc_imm(0x20);
    CHECK(a == 0x90 && c == 0);
    clc();
    lda_imm(0x00);
    sbc_imm(0x00);
    CHECK(a == 0x99 && c == 0);
    cld();
}

static void compares(void) {
    lda_imm(0x40);
    cmp_imm(0x40);
    CHECK(z == 1 && c == 1 && n == 0);
    cmp_imm(0x41);
    CHECK(z == 0 && c == 0 && n == 1);
    ldx_imm(0x10);
    cpx_imm(0x01);
    CHECK(z == 0 && c == 1 && n == 0);
    MEM(0xc000) = 0x80;
    ldy_imm(0x00);
    cpy_mem(0xc000);
    CHECK(c == 0 && n == 1);
}

static void shifts(void) {
    lda_imm(0x81);
    asl_a();
    CHECK(a == 0x02 && c == 1 && n == 0);
    ror_a();
    CHECK(a == 0x81 && c == 0 && n == 1);
    rol_a();
    CHECK(a == 0x02 && c == 1);
    lsr_a();
    CHECK(a == 0x01 && c == 0 && n == 0);
    lsr_a();
    CHECK(a == 0x00 && c == 1 && z == 1);
    MEM(0xc000) = 0x40;
    asl_mem(0xc000);
    CHECK(MEM(0xc000) == 0x80 && c == 0 && n == 1);
    sec();
    rol_mem(0xc000);
    CHECK(MEM(0xc000) == 0x01 && c == 1);
    ror_mem(0xc000);
    CHECK(MEM(0xc000) == 0x80 && c == 1);
    lsr_mem(0xc000);
    CHECK(MEM(0xc000) == 0x40 && c == 0);
}

static void increments(void) {
    MEM(0xc000) = 0xff;
    inc_mem(0xc000);
    CHECK(MEM(0xc000) == 0x00 && z == 1);
    dec_mem(0xc000);
    CHECK(MEM(0xc000) == 0xff && n == 1);
    ldx_imm(0xff);
    inx();
    CHECK(x == 0 && z == 1);
    dex();
    CHECK(x == 0xff && n == 1);
    ldy_imm(0x01);
    dey();
    CHECK(y == 0 && z == 1);
    iny();
    CHECK(y == 1 && z == 0);
}

static void flags(void) {
    sec();
    CHECK(c == 1);
    clc();
    CHECK(c == 0);
    sei();
    CHECK(i == 1);
    cli();
    CHECK(i == 0);
    sed();
    CHECK(d == 1);
    cld();
    CHECK(d == 0);
    v = 1;
    clv();
    CHECK(v == 0);
    nop();
    nop_imm(0x12);
    nop_mem(0xc000);
}

static void addressing(void) {
    ldx_imm(0x10);
    CHECK(ZPX(0xf8) == 0x08);
    ldy_imm(0x02);
    CHECK(ZPY(0xfe) == 0x00);
    MEM(0xfb) = 0x10;
    MEM(0xfc) = 0xc0;
    ldy_imm(0x05);
    CHECK(INDY(0xfb) == 0xc015);
    ldx_imm(0x02);
    MEM(0xfd) = 0x20;
    MEM(0xfe) = 0xc0;
    CHECK(INDX(0xfb) == 0xc020);
    MEM(0xc000 + 0x03) = 0x33;
    ldx_imm(0x03);
    lda_mem(0xc000 + x);
    CHECK(a == 0x33);
#ifndef __OSCAR64C__
    // Pointers wrap in the zero page: $ff's high byte is at $00.
    MEM(0xff) = 0x34;
    MEM(0x00) = 0x12;
    MEM(0x100) = 0x56;
    ldy_imm(0x00);
    CHECK(INDY(0xff) == 0x1234);
    ldx_imm(0x00);
    CHECK(INDX(0xff) == 0x1234);
#endif
}

static void stack(void) {
    m6502_byte saved = sp;
    sp = 0x20;
    lda_imm(0x42);
    pha();
    CHECK(sp == 0x1f && MEM(0x120) == 0x42);
    lda_imm(0x00);
    pla();
    CHECK(a == 0x42 && sp == 0x20 && n == 0 && z == 0);
    sec();
    cld();
    cli();
    lda_imm(0x80);
    php();
    CHECK(MEM(0x120) == 0xb1);
    clc();
    lda_imm(0x01);
    plp();
    CHECK(c == 1 && n == 1 && z == 0 && v == 0 && d == 0 && i == 0);
    jsr(0xc012);
    CHECK(sp == 0x1e && MEM(0x120) == 0xc0 && MEM(0x11f) == 0x12);
    sp = saved;
}

static m6502_byte depth;

static void subroutine(void) {
    depth = sp;
    lda_imm(0x07);
    rts();
}

static void handler(void) {
    clc();
    sed();
    rti();
}

static void calls(void) {
    m6502_byte saved = sp;
    sp = 0x20;
    jsr(0xc002);
    subroutine();
    CHECK(depth == 0x1e && sp == 0x20 && a == 0x07);
    sec();
    cld();
    cli();
    m6502_interrupt(handler);
    CHECK(sp == 0x20 && c == 1 && d == 0 && i == 0);
    sp = saved;
}

static void illegal(void) {
    MEM(0xc000) = 0x01;
    lda_imm(0x00);
    dcp_mem(0xc000);
    CHECK(MEM(0xc000) == 0x00 && z == 1 && c == 1);
    sec();
    cld();
    lda_imm(0x10);
    isc_mem(0xc000);
    CHECK(MEM(0xc000) == 0x01 && a == 0x0f && c == 1);
    MEM(0xc000) = 0x81;
    lda_imm(0x10);
    slo_mem(0xc000);
    CHECK(MEM(0xc000) == 0x02 && a == 0x12 && c == 1);
    clc();
    MEM(0xc000) = 0x81;
    lda_imm(0xff);
    rla_mem(0xc000);
    CHECK(MEM(0xc000) == 0x02 && a == 0x02 && c == 1);
    MEM(0xc000) = 0x03;
    lda_imm(0xff);
    sre_mem(0xc000);
    CHECK(MEM(0xc000) == 0x01 && a == 0xfe && c == 1);
    sec();
    MEM(0xc000) = 0x02;
    lda_imm(0x10);
    rra_mem(0xc000);
    CHECK(MEM(0xc000) == 0x81 && a == 0x91 && c == 0);
    lda_imm(0xff);
    anc_imm(0x80);
    CHECK(a == 0x80 && c == 1 && n == 1);
    lda_imm(0x0f);
    alr_imm(0x03);
    CHECK(a == 0x01 && c == 1);
    sec();
    lda_imm(0xff);
    arr_imm(0xff);
    CHECK(a == 0xff && c == 1 && v == 0);
    clc();
    lda_imm(0xff);
    arr_imm(0x80);
    CHECK(a == 0x40 && c == 1 && v == 1);
    lda_imm(0xf0);
    ldx_imm(0x3c);
    axs_imm(0x10);
    CHECK(x == 0x20 && c == 1);
    lax_imm(0x81);
    CHECK(a == 0x81 && x == 0x81 && n == 1);
}

static const m6502_byte bytes[] = {0x01, 0x02, 0x03};
static const M6502Segment segments[] = {{0xc010, 2, bytes}, {0xc020, 1, bytes + 2}};

static void load(void) {
    MEM(0xc012) = 0x00;
    m6502_load(segments, 2);
    CHECK(MEM(0xc010) == 0x01 && MEM(0xc011) == 0x02 && MEM(0xc012) == 0x00 && MEM(0xc020) == 0x03);
}

int main(void) {
    loads();
    transfers();
    logic();
    binary_arithmetic();
    decimal_arithmetic();
    compares();
    shifts();
    increments();
    flags();
    addressing();
    stack();
    calls();
    illegal();
    load();
    printf("%d failed\n", failures);
    return failures;
}
