/*
 * gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 * y[i] = alpha * sum_j A[i,j]*x[j] + beta * sum_j B[i,j]*x[j]
 *
 * x86-64, SysV AMD64 ABI, GNU assembler (AT&T syntax), SSE2 + AVX only.
 * Leaf function: no callee-saved registers, no stack frame, no calls.
 * `tmp` is not needed (both row dot products are fused), so it is ignored.
 */

        .file   "gesummv.S"

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /*
         * Arguments:
         *   rdi = n          (never modified)
         *   xmm0 = alpha     -> xmm14
         *   xmm1 = beta      -> xmm15
         *   rsi = A          -> A cursor
         *   rdx = B          -> B cursor
         *   rcx = tmp        -> ignored, re-used as x cursor
         *   r8  = x          -> x base (constant)
         *   r9  = y          -> y cursor (write only)
         *
         * rax = remaining rows
         */
        vmovapd %xmm0, %xmm14              /* alpha */
        vmovapd %xmm1, %xmm15              /* beta  */

        movq    %rdi, %rax                 /* rows left = n */
        testq   %rax, %rax
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ---- per row: zero accumulators ---- */
        vpxor   %ymm3, %ymm3, %ymm3        /* accA0 */
        vpxor   %ymm4, %ymm4, %ymm4        /* accA1 */
        vpxor   %ymm7, %ymm7, %ymm7        /* accB0 */
        vpxor   %ymm8, %ymm8, %ymm8        /* accB1 */
        vxorpd  %xmm12, %xmm12, %xmm12     /* scalar tail sum for A */
        vxorpd  %xmm13, %xmm13, %xmm13     /* scalar tail sum for B */

        /* ---- per row: loop bounds from n ---- */
        movq    %rdi, %r10
        shrq    $3, %r10                   /* L1 = n >> 3 (8-element blocks) */
        movq    %rdi, %r11
        andq    $3, %r11                   /* T  = n & 3  (scalar elements)  */
        movq    %r8, %rcx                  /* restart x cursor at x[0]      */

        testq   %r10, %r10
        jz      .Lchunk4

        /* ---- main vector loop: 8 elements per iteration ---- */
        .p2align 4
.Lloop8:
        vmovupd (%rcx), %ymm0              /* x[j .. j+3]   */
        vmovupd 32(%rcx), %ymm1            /* x[j+4 .. j+7] */

        vmovupd (%rsi), %ymm2              /* A[i, j .. j+3]   */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3

        vmovupd 32(%rsi), %ymm2            /* A[i, j+4 .. j+7] */
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        vmovupd (%rdx), %ymm2              /* B[i, j .. j+3]   */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm7, %ymm7

        vmovupd 32(%rdx), %ymm2            /* B[i, j+4 .. j+7] */
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8

        addq    $64, %rcx
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %r10
        jnz     .Lloop8

        /* ---- optional leftover 4-element chunk (n & 4 != 0) ---- */
.Lchunk4:
        testl   $4, %edi                   /* bit 2 of n == (n>>2)&1 */
        jz      .Ltail_test

        vmovupd (%rcx), %ymm0              /* x[j .. j+3] */
        vmovupd (%rsi), %ymm2              /* A[i, j .. j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd (%rdx), %ymm2              /* B[i, j .. j+3] */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm7, %ymm7

        addq    $32, %rcx
        addq    $32, %rsi
        addq    $32, %rdx

        /* ---- scalar tail: 0..3 elements ---- */
.Ltail_test:
        testq   %r11, %r11
        jz      .Lreduce

.Ltail:
        vmovsd  (%rcx), %xmm0              /* x[j]    */
        vmovsd  (%rsi), %xmm1              /* A[i,j]  */
        vmovsd  (%rdx), %xmm2              /* B[i,j]  */
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm12, %xmm12
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm13, %xmm13

        addq    $8, %rcx
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r11
        jnz     .Ltail

        /* ---- horizontal reduction, scale, combine, store ---- */
.Lreduce:
        /* A part */
        vaddpd  %ymm4, %ymm3, %ymm5        /* 4 lane partial sums */
        vextractf128 $1, %ymm5, %xmm0
        vaddpd  %xmm5, %xmm0, %xmm0        /* 2 partial sums      */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0        /* full dot(A[i,:],x)  */
        vaddsd  %xmm12, %xmm0, %xmm0       /* + scalar tail       */
        vmulsd  %xmm14, %xmm0, %xmm0       /* * alpha             */

        /* B part */
        vaddpd  %ymm8, %ymm7, %ymm5
        vextractf128 $1, %ymm5, %xmm1
        vaddpd  %xmm5, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1        /* full dot(B[i,:],x)  */
        vaddsd  %xmm13, %xmm1, %xmm1       /* + scalar tail       */
        vmulsd  %xmm15, %xmm1, %xmm1       /* * beta              */

        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)               /* y[i] = ...          */
        addq    $8, %r9

        decq    %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
