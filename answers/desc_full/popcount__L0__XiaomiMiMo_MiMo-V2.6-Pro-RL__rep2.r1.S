/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *     counts[i] = number of set bits of a[i],   i = 0 .. n-1
 *
 * System V AMD64 ABI arguments:
 *     %rdi = n,  %rsi = a,  %rdx = counts
 *
 * Implementation notes
 * --------------------
 * Only baseline x86-64 (SSE2) instructions are used: no CPUID, no
 * XGETBV, no AVX/AVX2 and no POPCNT.  This guarantees the code can
 * never raise SIGILL on any x86-64 processor.
 *
 * Algorithm: the classic SWAR population count
 *     x = x - ((x >> 1) & 0x5555..)
 *     x = (x & 0x3333..) + ((x >> 2) & 0x3333..)
 *     x = (x + (x >> 4)) & 0x0f0f..
 * is applied with 64-bit-lane shifts (PSRLQ) to two 128-bit chunks at a
 * time; PSADBW then adds up the eight per-byte results of each 64-bit
 * lane in one instruction and zero-extends the sum over all 64 bits of
 * that lane, so the 128-bit result can be stored straight into counts[]
 * as two longs.
 *
 * Only caller-saved registers (%rax, %rcx, %rdi, %rsi, %rdx, %r8-%r10,
 * %xmm0-%xmm6) are used; no other function is called.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .align  16
popcount:
        .cfi_startproc

        movq    %rdi, %rcx              /* rcx = n                     */
        movq    %rdx, %rdi              /* rdi = counts                */

        /* masks, one copy in a GPR (for the scalar tail) and one
           broadcast to both 64-bit lanes of an xmm register            */
        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0f0f0f0f0f0f0f0f, %r10

        movq    %r8,  %xmm4
        movq    %r9,  %xmm5
        movq    %r10, %xmm6
        punpcklqdq %xmm4, %xmm4         /* replicate to both lanes      */
        punpcklqdq %xmm5, %xmm5
        punpcklqdq %xmm6, %xmm6
        pxor    %xmm3, %xmm3            /* zero operand for PSADBW      */

        movq    %rcx, %rax
        shrq    $2, %rax                /* number of 4-word blocks      */
        je      .Ltail2

        .p2align 4
.Lloop4:
        movdqu  (%rsi), %xmm0           /* a[i], a[i+1]                  */
        movdqu  16(%rsi), %xmm1         /* a[i+2], a[i+3]                */
        addq    $32, %rsi

        /* ---------- 2 words: a[i], a[i+1] ---------- */
        movdqa  %xmm0, %xmm2
        psrlq   $1, %xmm2
        pand    %xmm4, %xmm2
        psubb   %xmm2, %xmm0            /* counts per 2-bit field       */

        movdqa  %xmm0, %xmm2
        psrlq   $2, %xmm2
        pand    %xmm5, %xmm2
        pand    %xmm5, %xmm0
        paddb   %xmm2, %xmm0            /* counts per 4-bit field       */

        movdqa  %xmm0, %xmm2
        psrlq   $4, %xmm2
        paddb   %xmm2, %xmm0
        pand    %xmm6, %xmm0            /* counts per byte              */

        psadbw  %xmm3, %xmm0            /* sum of the 8 bytes per lane  */
        movdqu  %xmm0, (%rdi)           /* zero-extended -> 2 longs     */

        /* ---------- 2 words: a[i+2], a[i+3] ---------- */
        movdqa  %xmm1, %xmm2
        psrlq   $1, %xmm2
        pand    %xmm4, %xmm2
        psubb   %xmm2, %xmm1

        movdqa  %xmm1, %xmm2
        psrlq   $2, %xmm2
        pand    %xmm5, %xmm2
        pand    %xmm5, %xmm1
        paddb   %xmm2, %xmm1

        movdqa  %xmm1, %xmm2
        psrlq   $4, %xmm2
        paddb   %xmm2, %xmm1
        pand    %xmm6, %xmm1

        psadbw  %xmm3, %xmm1
        movdqu  %xmm1, 16(%rdi)
        addq    $32, %rdi

        decq    %rax
        jne     .Lloop4

        /* ---------- 2 words left? ---------- */
.Ltail2:
        testq   $2, %rcx
        jz      .Ltail1

        movdqu  (%rsi), %xmm0
        addq    $16, %rsi

        movdqa  %xmm0, %xmm2
        psrlq   $1, %xmm2
        pand    %xmm4, %xmm2
        psubb   %xmm2, %xmm0

        movdqa  %xmm0, %xmm2
        psrlq   $2, %xmm2
        pand    %xmm5, %xmm2
        pand    %xmm5, %xmm0
        paddb   %xmm2, %xmm0

        movdqa  %xmm0, %xmm2
        psrlq   $4, %xmm2
        paddb   %xmm2, %xmm0
        pand    %xmm6, %xmm0

        psadbw  %xmm3, %xmm0
        movdqu  %xmm0, (%rdi)
        addq    $16, %rdi

        /* ---------- 1 word left? (scalar SWAR) ---------- */
.Ltail1:
        testq   $1, %rcx
        jz      .Ldone

        movq    (%rsi), %rcx
        movq    %rcx, %rax
        shrq    $1, %rax
        andq    %r8, %rax
        subq    %rax, %rcx              /* counts per 2-bit field      */

        movq    %rcx, %rax
        shrq    $2, %rax
        andq    %r9, %rax
        andq    %r9, %rcx
        addq    %rax, %rcx              /* counts per 4-bit field      */

        movq    %rcx, %rax
        shrq    $4, %rax
        addq    %rcx, %rax
        andq    %r10, %rax              /* counts per byte             */

        movq    %rax, %rcx
        shrq    $8, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $16, %rcx
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $32, %rcx
        addq    %rcx, %rax              /* total in the low byte       */
        andq    $0xff, %rax             /* clear the garbage above it  */

        movq    %rax, (%rdi)

.Ldone:
        ret
        .cfi_endproc
        .size   popcount, .-popcount

        .section        .note.GNU-stack,"",@progbits
