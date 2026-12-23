/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = number of 1 bits in the 64-bit value a[i],  0 <= i < n
 *
 *  - System V AMD64: n in %rdi, a in %rsi, counts in %rdx
 *  - only SSE2 is used (baseline for x86-64), nothing is called,
 *    no callee-saved register is touched, no stack space is used
 *  - a and counts may be unaligned; only exactly n longs are written
 */

        .text

/* -------------------------------------------------------------------
 * macro:  popcnt2  d, t
 *   d : data register, holds 2 x unsigned long (unsigned 64-bit words)
 *   t : scratch register
 * Result: each 64-bit lane of d holds the population count of the
 * original lane value, zero-extended to 64 bits (so the register can be
 * stored directly as two `long`s).
 * Uses the masks kept in %xmm5 (0x55..), %xmm6 (0x33..), %xmm7 (0x0f..).
 * ----------------------------------------------------------------- */
        .macro  popcnt2 d, t
        /* x = x - ((x >> 1) & 0x5555...) : bit pair counts            */
        movdqa  \d,   \t
        psrlq   $1,   \t
        pand    %xmm5, \t
        psubq   \t,   \d

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) : nibble sums   */
        movdqa  \d,   \t
        psrlq   $2,   \t
        pand    %xmm6, \t
        pand    %xmm6, \d
        paddq   \t,   \d

        /* x = (x + (x >> 4)) & 0x0f0f... : byte sums (0..8 each)      */
        movdqa  \d,   \t
        psrlq   $4,   \t
        paddq   \t,   \d
        pand    %xmm7, \d

        /* add the bytes of each 64-bit lane together (no carry out)    */
        movdqa  \d,   \t
        psrlq   $8,   \t
        paddq   \t,   \d

        movdqa  \d,   \t
        psrlq   $16,  \t
        paddq   \t,   \d

        movdqa  \d,   \t
        psrlq   $32,  \t
        paddq   \t,   \d

        /* keep only the low byte of each lane -> zero-extended count   */
        psllq   $56,  \d
        psrlq   $56,  \d
        .endm

        .globl  popcount
        .type   popcount, @function
        .p2align 4,,15
popcount:
        movdqa  .LC0(%rip), %xmm5          /* 0x5555555555555555 */
        movdqa  .LC1(%rip), %xmm6          /* 0x3333333333333333 */
        movdqa  .LC2(%rip), %xmm7          /* 0x0f0f0f0f0f0f0f0f */

        movq    %rdi, %rcx                 /* elements still to do   */
        testb   $1, %cl
        je      .Lbody

        /* odd n: peel off one element (loads/stores 8 bytes only) */
        movq    (%rsi), %xmm0
        popcnt2 %xmm0, %xmm1
        movq    %xmm0, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx

.Lbody:
        cmpq    $4, %rcx
        jb      .Ltail
        .p2align 4
.Lloop:
        movdqu  (%rsi),  %xmm0             /* 4 input words (32 B)    */
        movdqu  16(%rsi), %xmm2
        popcnt2 %xmm0, %xmm1
        popcnt2 %xmm2, %xmm3
        movdqu  %xmm0, (%rdx)              /* 4 output longs (32 B)   */
        movdqu  %xmm2, 16(%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop

.Ltail:
        cmpq    $2, %rcx
        jb      .Ldone
        movdqu  (%rsi), %xmm0              /* remaining pair          */
        popcnt2 %xmm0, %xmm1
        movdqu  %xmm0, (%rdx)

.Ldone:
        ret
        .size   popcount, .-popcount

        .section        .rodata
        .p2align 4
.LC0:   .quad   0x5555555555555555, 0x5555555555555555
.LC1:   .quad   0x3333333333333333, 0x3333333333333333
.LC2:   .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

        .section        .note.GNU-stack,"",@progbits
