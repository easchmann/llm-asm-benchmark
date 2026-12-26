/*
 *    void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 *    System V AMD64 calling convention:
 *        rdi = w , rsi = reps , rdx = u , rcx = len
 *
 *    reps times:
 *        for i = 1 .. len-2 :  w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *        for i = 1 .. len-2 :  u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *    Elements 0 and len-1 of both arrays are never written.
 *
 *    SSE2, 2 doubles per vector.  Groups of 4 interior elements are
 *    processed with two vectors so the middle loads are shared.
 *    Add order is ((a+b)+c), exactly like the C expression, and the
 *    division is a real IEEE division by 3.0, so results match the
 *    scalar reference bit for bit.
 *
 *    NOTE: the divisor 3.0 must be present in BOTH vector lanes
 *    (movsd from memory zeroes the upper lane!).
 */

        .section        .rodata
        .p2align 4
.LC_three_v:
        .quad   0x4008000000000000              /* (double) 3.0 */
        .quad   0x4008000000000000              /* (double) 3.0 */

        .text

/* ------------------------------------------------------------------
 * sweep SRC, DST, TAG
 *    Writes DST[1..len-2] = 3-point means of SRC[1..len-2].
 * In : rax = (len-2) >> 1        number of 2-wide vector blocks
 *      r11 = (len-2) & 1        0 or 1 trailing scalar element
 *      xmm3 = {3.0, 3.0}
 * Ends with rsi/rdi/rdx/rax/r11/xmm3 unchanged,
 * clobbers r8, r9, r10, xmm0-7.
 * ------------------------------------------------------------------ */
        .macro  sweep SRC, DST, TAG
        leaq    8(\SRC), %r8                    /* r8 = &src[1] */
        leaq    8(\DST), %r9                    /* r9 = &dst[1] */
        movq    %rax, %r10
        shrq    $1, %r10                        /* groups of 4 elements */
        jz      .Lskip_g_\TAG

.Lgrp_\TAG:
        movupd  -8(%r8), %xmm0                  /* src[i-1], src[i]     */
        movupd   0(%r8), %xmm1                  /* src[i]  , src[i+1]   */
        movupd   8(%r8), %xmm2                  /* src[i+1], src[i+2]   */
        movupd  16(%r8), %xmm6                  /* src[i+2], src[i+3]   */
        movupd  24(%r8), %xmm7                  /* src[i+3], src[i+4]   */
        movapd  %xmm2, %xmm4
        addpd   %xmm1, %xmm0                    /* (a+b)                */
        addpd   %xmm2, %xmm0                    /* ((a+b)+c)  -> wins i,i+1   */
        addpd   %xmm6, %xmm4                    /* (a+b)                */
        addpd   %xmm7, %xmm4                    /* ((a+b)+c)  -> wins i+2,i+3 */
        divpd   %xmm3, %xmm0
        divpd   %xmm3, %xmm4
        movupd  %xmm0,   0(%r9)                 /* dst[i]  , dst[i+1]   */
        movupd  %xmm4,  16(%r9)                 /* dst[i+2], dst[i+3]   */
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     .Lgrp_\TAG
.Lskip_g_\TAG:

        testq   $1, %rax                        /* one 2-wide block left? */
        je      .Lskip_b_\TAG
        movupd  -8(%r8), %xmm0                  /* src[i-1], src[i]     */
        movupd   0(%r8), %xmm1                  /* src[i]  , src[i+1]   */
        movupd   8(%r8), %xmm2                  /* src[i+1], src[i+2]   */
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        divpd   %xmm3, %xmm0
        movupd  %xmm0,   0(%r9)
        addq    $16, %r8
        addq    $16, %r9
.Lskip_b_\TAG:

        testq   %r11, %r11                      /* at most one scalar element */
        je      .Lskip_t_\TAG
        movsd   -8(%r8), %xmm0                  /* src[i-1]   */
        addsd    0(%r8), %xmm0                  /* + src[i]   */
        addsd    8(%r8), %xmm0                  /* + src[i+1] */
        divsd   %xmm3, %xmm0
        movsd   %xmm0,   0(%r9)
.Lskip_t_\TAG:
        .endm

        .p2align 4
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        cmpq    $1, %rsi                        /* reps >= 1 (safe guard) */
        jl      .Ldone
        cmpq    $3, %rcx                        /* len >= 3 (safe guard)  */
        jl      .Ldone

        /* 3.0 in BOTH lanes - movupd, not movsd */
        movupd  .LC_three_v(%rip), %xmm3

        movq    %rcx, %rax
        subq    $2, %rax                        /* N = len-2 interior elems */
        movq    %rax, %r11
        andq    $1, %r11                        /* scalar tail (0 or 1)     */
        shrq    $1, %rax                        /* V = N>>1 wide blocks     */

.Lreps:
        sweep   %rdx, %rdi, w                   /* w[i] = mean3 of u        */
        sweep   %rdi, %rdx, u                   /* u[i] = mean3 of new w    */
        subq    $1, %rsi
        jnz     .Lreps

.Ldone:
        ret

        .size   avg3_sweeps, .-avg3_sweeps
        .section        .note.GNU-stack,"",@progbits
