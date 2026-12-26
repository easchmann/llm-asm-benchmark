/*
 *    void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 *    System V AMD64 calling convention:
 *        rdi = w , rsi = reps , rdx = u , rcx = len
 *
 *    reps times:
 *        for i = 1 .. len-2 :  w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *        for i = 1 .. len-2 :  u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *    Elements 0 and len-1 are never written.
 *
 *    Implementation: SSE2, 2 doubles per vector, unrolled by 2 vector
 *    blocks (4 interior elements per iteration) so that the middle
 *    load of one window serves both windows.  The add order is
 *    ((a+b)+c) exactly like the C expression, and the division is a
 *    real IEEE division by 3.0, so results are bit identical.
 */

        .section        .rodata
        .p2align 3
.LC_three:
        .quad   0x4008000000000000              /* (double) 3.0 */

        .text

/* ------------------------------------------------------------------
 * sweep SR, DR
 *    writes DR[1..len-2] from the 3-point means of SR.
 * In : rax = (len-2) >> 1                       (2-wide vector blocks)
 *      r11 = (len-2) & 1                        (0 or 1 scalar element)
 *      xmm3 = 3.0
 * Out: DR updated, SR untouched
 * Clobbers: r8, r9, r10, xmm0,1,2,4,6,7   (all volatile registers)
 * ------------------------------------------------------------------ */
        .macro  sweep SR, DR
        leaq    8(\SR), %r8                     /* r8 = &src[1]  */
        leaq    8(\DR), %r9                     /* r9 = &dst[1]  */
        movq    %rax, %r10
        shrq    $1, %r10                        /* groups of 4 elements */
        je      .Lskip_grp\@

.Lgrp\@:
        movupd  -8(%r8), %xmm0                  /* src[i-1], src[i]     */
        movupd   0(%r8), %xmm1                  /* src[i]  , src[i+1]   */
        movupd   8(%r8), %xmm2                  /* src[i+1], src[i+2]   */
        movupd  16(%r8), %xmm6                  /* src[i+2], src[i+3]   */
        movupd  24(%r8), %xmm7                  /* src[i+3], src[i+4]   */
        movapd  %xmm2, %xmm4
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0                    /* window 1 sum         */
        addpd   %xmm6, %xmm4
        addpd   %xmm7, %xmm4                    /* window 2 sum         */
        divpd   %xmm3, %xmm0
        divpd   %xmm3, %xmm4
        movupd  %xmm0,   0(%r9)                 /* dst[i]  , dst[i+1]   */
        movupd  %xmm4,  16(%r9)                 /* dst[i+2], dst[i+3]   */
        addq    $32, %r8
        addq    $32, %r9
        decq    %r10
        jnz     .Lgrp\@
.Lskip_grp\@:

        testq   $1, %rax                        /* one 2-wide block left? */
        je      .Lskip_blk\@
        movupd  -8(%r8), %xmm0
        movupd   0(%r8), %xmm1
        movupd   8(%r8), %xmm2
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        divpd   %xmm3, %xmm0
        movupd  %xmm0,   0(%r9)
        addq    $16, %r8
        addq    $16, %r9
.Lskip_blk\@:

        testq   %r11, %r11                      /* at most one element   */
        je      .Lskip_tail\@
        movsd   -8(%r8), %xmm0
        addsd    0(%r8), %xmm0
        addsd    8(%r8), %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0,   0(%r9)
.Lskip_tail\@:
        .endm

        .p2align 4
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        cmpl    $1, %esi                       /* reps >= 1 (safe guard) */
        jl      .Ldone
        cmpq    $3, %rcx                       /* len >= 3 (safe guard)  */
        jl      .Ldone

        movsd   .LC_three(%rip), %xmm3         /* 3.0                    */

        movq    %rcx, %rax
        subq    $2, %rax                       /* N = len-2 interior     */
        movq    %rax, %r11
        andq    $1, %r11                       /* scalar tail (0 or 1)   */
        shrq    $1, %rax                       /* 2-wide vector blocks   */

.Lreps:
        sweep   %rdx, %rdi                     /* w[i] = mean3 of u      */
        sweep   %rdi, %rdx                     /* u[i] = mean3 of new w  */
        subq    $1, %rsi
        jnz     .Lreps

.Ldone:
        ret

        .size   avg3_sweeps, .-avg3_sweeps
        .section        .note.GNU-stack,"",@progbits
