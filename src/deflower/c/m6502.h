// m6502.h: the 6502 instructions for the C that `deflower --c` writes (issue 0158).
//
// Each instruction sets the registers and flags as the 6502 does. The C builds
// with oscar64 and with gcc or clang. Define M6502_IMPLEMENTATION in one file
// before including it, for the registers, the PC's memory and m6502_load.
//
// The port supplies:
//   void m6502_untranslated(m6502_word address, const char *instruction);
//       called where the C couldn't express the original (an instruction
//       whose opcode the code writes, an illegal opcode without a stable
//       meaning, a computed jump to an address without a routine, ...); it
//       shouldn't return.
//   void m6502_call(m6502_word address);
//       a jsr or jmp to memory the binary doesn't load, like a ROM routine
//       without a banked name.
//   the functions of the banked names it calls (chrout(), ...).
// A jsr pushes its return address before calling either, as on the 6502,
// so they return with rts(); a jmp to them doesn't, and their rts()
// returns to the caller's caller.
// MEM can be defined before the include, to hook I/O.

#ifndef M6502_H
#define M6502_H

typedef unsigned char m6502_byte;
typedef unsigned short m6502_word;

typedef struct {
    m6502_word address;
    m6502_word size;
    const m6502_byte *bytes;
} M6502Segment;

#ifndef MEM
#ifdef __OSCAR64C__
#define MEM(address) (*(volatile m6502_byte *)(m6502_word)(address))
#else
extern m6502_byte m6502_memory[0x10000];
#define MEM(address) m6502_memory[(m6502_word)(address)]
#endif
#endif

// The registers, and the flags as 0 or 1.
extern m6502_byte a, x, y, sp;
extern m6502_byte c, z, n, v, d, i;

void m6502_untranslated(m6502_word address, const char *instruction);
void m6502_call(m6502_word address);

#ifdef M6502_IMPLEMENTATION
m6502_byte a, x, y, sp = 0xff;
m6502_byte c, z, n, v, d, i = 1;
#ifndef __OSCAR64C__
m6502_byte m6502_memory[0x10000];
#endif
#endif

#define UNTRANSLATED(address, instruction) m6502_untranslated(address, instruction)

// Hooks the port can define before the include (issues 0161, 0162).
// M6502_LOOP runs before each backward branch or jump is taken, with the
// branch's address and the cycles of one pass through the loop, roughly: a
// place to run the interrupt handler or move the raster on, so a wait loop
// ends. M6502_RESET_STACK runs after a txs that sets the stack to a constant,
// with the address the code goes on at: the C functions that called down to
// here are still on the C stack, and a port can longjmp out of them.
#ifndef M6502_LOOP
#define M6502_LOOP(address, cycles) ((void)0)
#endif
#ifndef M6502_RESET_STACK
#define M6502_RESET_STACK(address) ((void)0)
#endif

// Addressing modes: the address an operand names.
#define ZPX(base) ((m6502_byte)((base) + x))
#define ZPY(base) ((m6502_byte)((base) + y))
#define INDX(base) m6502_pointer(ZPX(base))
#define INDY(base) ((m6502_word)(m6502_pointer(base) + y))

// The address in the zero page at the address, its high byte wrapping to $00.
static inline m6502_word m6502_pointer(m6502_byte address) {
    m6502_word low = MEM(address);
    m6502_word high = MEM((m6502_byte)(address + 1));
    return (m6502_word)(low | high << 8);
}

// The word at the address, as an absolute operand or a vector holds it.
static inline m6502_word m6502_word_at(m6502_word address) {
    m6502_word low = MEM(address);
    m6502_word high = MEM((m6502_word)(address + 1));
    return (m6502_word)(low | high << 8);
}

// Where a jmp (pointer) goes: the high byte from $xx00 for a pointer at $xxff,
// as on the 6502.
static inline m6502_word m6502_vector(m6502_word pointer) {
    m6502_word low = MEM(pointer);
    m6502_word high = MEM((m6502_word)((pointer & 0xff00) | ((pointer + 1) & 0x00ff)));
    return (m6502_word)(low | high << 8);
}

static inline m6502_byte m6502_nz(m6502_byte value) {
    z = value == 0;
    n = value >> 7;
    return value;
}

// The stack.
static inline void m6502_push(m6502_byte value) {
    MEM(0x100 + sp) = value;
    sp--;
}

static inline m6502_byte m6502_pull(void) {
    sp++;
    return MEM(0x100 + sp);
}

// The address an rts would return to, minus one: low byte, then high byte.
static inline m6502_word m6502_pull_address(void) {
    m6502_word low = m6502_pull();
    m6502_word high = m6502_pull();
    return (m6502_word)(low | high << 8);
}

static inline m6502_byte m6502_status(void) {
    return (m6502_byte)(n << 7 | v << 6 | 0x30 | d << 3 | i << 2 | z << 1 | c);
}

static inline void m6502_set_status(m6502_byte status) {
    n = status >> 7;
    v = (status >> 6) & 1;
    d = (status >> 3) & 1;
    i = (status >> 2) & 1;
    z = (status >> 1) & 1;
    c = status & 1;
}

// Arithmetic, with decimal mode as the NMOS 6502 has it. The carry comes
// first in the sums: oscar64 (October 2026) drops `a` from `a + value + c`
// when c was just set from a bit, as by lsr.
static inline void m6502_adc(m6502_byte value) {
    if (d) {
        int low = c + (a & 0x0f) + (value & 0x0f);
        if (low > 9)
            low += 6;
        int high = (a >> 4) + (value >> 4) + (low > 0x0f);
        z = ((c + a + value) & 0xff) == 0;
        n = (high >> 3) & 1;
        v = (((high << 4) ^ a) & 0x80) && !((a ^ value) & 0x80);
        if (high > 9)
            high += 6;
        c = high > 0x0f;
        a = (m6502_byte)(high << 4 | (low & 0x0f));
    } else {
        unsigned sum = c + a + value;
        v = (~(a ^ value) & (a ^ sum) & 0x80) != 0;
        c = sum > 0xff;
        a = m6502_nz((m6502_byte)sum);
    }
}

static inline void m6502_sbc(m6502_byte value) {
    unsigned difference = a - value - (1 - c);
    v = ((a ^ value) & (a ^ difference) & 0x80) != 0;
    if (d) {
        int low = (a & 0x0f) - (value & 0x0f) - (1 - c);
        int high = (a >> 4) - (value >> 4);
        if (low & 0x10) {
            low -= 6;
            high--;
        }
        if (high & 0x10)
            high -= 6;
        c = difference < 0x100;
        m6502_nz((m6502_byte)difference);
        a = (m6502_byte)(high << 4 | (low & 0x0f));
    } else {
        c = difference < 0x100;
        a = m6502_nz((m6502_byte)difference);
    }
}

static inline void m6502_compare(m6502_byte reg, m6502_byte value) {
    c = reg >= value;
    m6502_nz((m6502_byte)(reg - value));
}

static inline m6502_byte m6502_asl(m6502_byte value) {
    c = value >> 7;
    return m6502_nz((m6502_byte)(value << 1));
}

static inline m6502_byte m6502_lsr(m6502_byte value) {
    c = value & 1;
    return m6502_nz(value >> 1);
}

static inline m6502_byte m6502_rol(m6502_byte value) {
    m6502_byte carry = c;
    c = value >> 7;
    return m6502_nz((m6502_byte)(value << 1 | carry));
}

static inline m6502_byte m6502_ror(m6502_byte value) {
    m6502_byte carry = c;
    c = value & 1;
    return m6502_nz((m6502_byte)(value >> 1 | carry << 7));
}

static inline void m6502_bit(m6502_byte value) {
    z = (a & value) == 0;
    n = value >> 7;
    v = (value >> 6) & 1;
}

// The instructions: _imm takes the value, _mem the address, _a works on a.
#define lda_imm(value) (a = m6502_nz(value))
#define lda_mem(address) (a = m6502_nz(MEM(address)))
#define ldx_imm(value) (x = m6502_nz(value))
#define ldx_mem(address) (x = m6502_nz(MEM(address)))
#define ldy_imm(value) (y = m6502_nz(value))
#define ldy_mem(address) (y = m6502_nz(MEM(address)))
#define sta_mem(address) (MEM(address) = a)
#define stx_mem(address) (MEM(address) = x)
#define sty_mem(address) (MEM(address) = y)

#define tax() (x = m6502_nz(a))
#define tay() (y = m6502_nz(a))
#define txa() (a = m6502_nz(x))
#define tya() (a = m6502_nz(y))
#define tsx() (x = m6502_nz(sp))
#define txs() (sp = x)

#define pha() m6502_push(a)
#define pla() (a = m6502_nz(m6502_pull()))
#define php() m6502_push(m6502_status())
#define plp() m6502_set_status(m6502_pull())

#define and_imm(value) (a = m6502_nz(a & (value)))
#define and_mem(address) (a = m6502_nz(a & MEM(address)))
#define ora_imm(value) (a = m6502_nz(a | (value)))
#define ora_mem(address) (a = m6502_nz(a | MEM(address)))
#define eor_imm(value) (a = m6502_nz(a ^ (value)))
#define eor_mem(address) (a = m6502_nz(a ^ MEM(address)))
#define bit_mem(address) m6502_bit(MEM(address))

#define adc_imm(value) m6502_adc(value)
#define adc_mem(address) m6502_adc(MEM(address))
#define sbc_imm(value) m6502_sbc(value)
#define sbc_mem(address) m6502_sbc(MEM(address))
#define cmp_imm(value) m6502_compare(a, value)
#define cmp_mem(address) m6502_compare(a, MEM(address))
#define cpx_imm(value) m6502_compare(x, value)
#define cpx_mem(address) m6502_compare(x, MEM(address))
#define cpy_imm(value) m6502_compare(y, value)
#define cpy_mem(address) m6502_compare(y, MEM(address))

static inline void inc_mem(m6502_word address) { MEM(address) = m6502_nz((m6502_byte)(MEM(address) + 1)); }
static inline void dec_mem(m6502_word address) { MEM(address) = m6502_nz((m6502_byte)(MEM(address) - 1)); }
#define inx() (x = m6502_nz((m6502_byte)(x + 1)))
#define iny() (y = m6502_nz((m6502_byte)(y + 1)))
#define dex() (x = m6502_nz((m6502_byte)(x - 1)))
#define dey() (y = m6502_nz((m6502_byte)(y - 1)))

#define asl_a() (a = m6502_asl(a))
#define lsr_a() (a = m6502_lsr(a))
#define rol_a() (a = m6502_rol(a))
#define ror_a() (a = m6502_ror(a))
static inline void asl_mem(m6502_word address) { MEM(address) = m6502_asl(MEM(address)); }
static inline void lsr_mem(m6502_word address) { MEM(address) = m6502_lsr(MEM(address)); }
static inline void rol_mem(m6502_word address) { MEM(address) = m6502_rol(MEM(address)); }
static inline void ror_mem(m6502_word address) { MEM(address) = m6502_ror(MEM(address)); }

#define clc() (c = 0)
#define sec() (c = 1)
#define cli() (i = 0)
#define sei() (i = 1)
#define cld() (d = 0)
#define sed() (d = 1)
#define clv() (v = 0)
#define nop() ((void)0)
#define nop_imm(value) ((void)0)
#define nop_mem(address) ((void)MEM(address))

// The illegal opcodes with a stable meaning.
#define lax_imm(value) (a = x = m6502_nz(value))
#define lax_mem(address) (a = x = m6502_nz(MEM(address)))
#define sax_mem(address) (MEM(address) = a & x)
// Each writes the changed byte back, then works with it as the 6502 does.
static inline void dcp_mem(m6502_word address) {
    m6502_byte value = (m6502_byte)(MEM(address) - 1);
    MEM(address) = value;
    m6502_compare(a, value);
}
static inline void isc_mem(m6502_word address) {
    m6502_byte value = (m6502_byte)(MEM(address) + 1);
    MEM(address) = value;
    m6502_sbc(value);
}
static inline void slo_mem(m6502_word address) {
    m6502_byte value = m6502_asl(MEM(address));
    MEM(address) = value;
    ora_imm(value);
}
static inline void rla_mem(m6502_word address) {
    m6502_byte value = m6502_rol(MEM(address));
    MEM(address) = value;
    and_imm(value);
}
static inline void sre_mem(m6502_word address) {
    m6502_byte value = m6502_lsr(MEM(address));
    MEM(address) = value;
    eor_imm(value);
}
static inline void rra_mem(m6502_word address) {
    m6502_byte value = m6502_ror(MEM(address));
    MEM(address) = value;
    m6502_adc(value);
}
#define anc_imm(value) (and_imm(value), c = n)
#define alr_imm(value) (a = m6502_lsr(a & (value)))
// arr in decimal mode differs; this is its binary meaning.
static inline void arr_imm(m6502_byte value) {
    a = m6502_nz((m6502_byte)((a & value) >> 1 | c << 7));
    c = (a >> 6) & 1;
    v = ((a >> 6) ^ (a >> 5)) & 1;
}
static inline void axs_imm(m6502_byte value) {
    m6502_byte both = a & x;
    c = both >= value;
    x = m6502_nz((m6502_byte)(both - value));
}

// Calls and returns. A jsr pushes its return address minus one, as on the
// 6502, then calls the routine's function; rts pulls it and returns.
#define jsr(return_address) (m6502_push((m6502_byte)((return_address) >> 8)), m6502_push((m6502_byte)(return_address)))
#define rts() do { sp += 2; return; } while (0)
#define rti() do { plp(); sp += 2; return; } while (0)

// Runs an interrupt handler as the 6502 enters one: the return address
// (none here) and the status pushed, interrupts off.
static inline void m6502_interrupt(void (*handler)(void)) {
    m6502_push(0);
    m6502_push(0);
    m6502_push((m6502_byte)(m6502_status() & ~0x10));
    i = 1;
    handler();
}

// Copies a binary's segments into memory.
static inline void m6502_load(const M6502Segment *segments, unsigned count) {
    for (unsigned s = 0; s < count; s++)
        for (unsigned k = 0; k < segments[s].size; k++)
            MEM(segments[s].address + k) = segments[s].bytes[k];
}

#endif
