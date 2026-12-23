/*
 * void scal(long n, double a, double *x);
 *
 * x[i] *= a for i = 0 .. n-1, updated in place.  n >= 1.
 *
 * System V AMD64 register assignment:
 *   n  (INTEGER class, 1st integer arg) -> %rdi
 *   a  (SSE class,     1st fp arg)      -> %xmm0
 *   x  (INTEGER class, 2nd integer arg) -> %rsi
 * FP arguments do NOT consume GPR slots, so the pointer x lands in
 * %rsi (not %rdx).
 *
 * Only SSE/AVX (VEX) instructions are used; no AVX-512, no calls.
 * x is not assumed to be aligned beyond 8 bytes: every memory access
 * uses an unaligned-safe form (vmovupd / vmovsd, and vmulpd only
 * with register operands).
 */
    .text
    .globl  scal
    .type   scal, @function
    .p2align 4
scal:
        /* ymm0 = { a, a, a, a } using only AVX1 instructions.
           This also leaves a in the low lane of %xmm0 for the tail. */
        vmovddup        %xmm0, %xmm0        /* xmm0 = { a, a }        */
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        movq    %rdi, %r8
        shrq    $4, %r8                     /* r8 = n / 16 (blocks)   */
        movq    %rdi, %r9
        andq    $15, %r9                    /* r9 = n % 16 (tail)     */

        testq   %r8, %r8
        je      .Ltail

        /* Main loop: 16 doubles (4 x 256-bit vectors) per iteration. */
        .p2align 4
.Lmain:
        vmovupd          0(%rsi), %ymm1
        vmovupd         32(%rsi), %ymm2
        vmovupd         64(%rsi), %ymm3
        vmovupd         96(%rsi), %ymm4
        vmulpd          %ymm0, %ymm1, %ymm1
        vmulpd          %ymm0, %ymm2, %ymm2
        vmulpd          %ymm0, %ymm3, %ymm3
        vmulpd          %ymm0, %ymm4, %ymm4
        vmovupd         %ymm1,  0(%rsi)
        vmovupd         %ymm2, 32(%rsi)
        vmovupd         %ymm3, 64(%rsi)
        vmovupd         %ymm4, 96(%rsi)
        addq    $128, %rsi
        decq    %r8
        jne     .Lmain

        /* Tail: the remaining n % 16 elements, one at a time. */
.Ltail:
        testq   %r9, %r9
        je      .Ldone
.Ltail_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1         /* xmm1 = xmm1 * a        */
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %r9
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

    .size scal, .-scal
    .section .note.GNU-stack, "", @progbits
