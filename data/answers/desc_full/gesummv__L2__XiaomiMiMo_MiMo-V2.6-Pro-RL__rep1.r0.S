/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * Computes   y = alpha * A * x + beta * B * x
 *
 * System V AMD64 calling convention:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A, B : n x n matrices, row-major  ->  element (i,j) at offset 8*(i*n+j)
 * tmp, x, y : vectors of length n
 *
 * tmp[i] receives (A*x)[i] (scratch, afterwards unused)
 * y[i]   = alpha*tmp[i] + beta*(B*x)[i]
 *
 * Uses AVX (256 bit, 4 doubles) with scalar tails.  SSE2/AVX/AVX2 only,
 * no AVX-512, no calls to other functions.
 *
 * Register map
 *   r12 = n                    (callee saved, preserved)
 *   r13 = rows left            (callee saved, preserved)
 *   r11 = 8*n = row stride in bytes
 *   rsi = cursor in A row, rdx = cursor in B row, rax = cursor in x
 *   r9  = y cursor, rcx = tmp cursor, r8 = x base
 *   rdi = elements left in current row
 *   xmm0 = alpha, xmm1 = beta (kept untouched all along)
 *   ymm2..ymm7  : temporaries
 *   ymm8,ymm9   : A accumulators, ymm10,ymm11 : B accumulators
 *   ymm12,ymm13 : scalar tails for A and B
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12              /* r12 = n                      */
        movq    %rdi, %r13              /* r13 = number of rows         */
        leaq    0(,%rdi,8), %r11        /* r11 = 8*n (row stride in B)  */

        .p2align 4
.Lrow:
        movq    %r8, %rax               /* restart x cursor             */
        movq    %r12, %rdi              /* elements left in this row    */
        vxorpd  %ymm8,  %ymm8,  %ymm8   /* A accumulators = 0           */
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10  /* B accumulators = 0           */
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %xmm12, %xmm12, %xmm12  /* A scalar tail accumulator    */
        vxorpd  %xmm13, %xmm13, %xmm13  /* B scalar tail accumulator    */

        cmpq    $8, %rdi
        jb      .Lrest

        .p2align 4
.Lmain:                                 /* 8 elements per iteration      */
        vmovupd (%rsi),     %ymm2       /* A[i][j..j+3]                 */
        vmovupd 32(%rsi),   %ymm3       /* A[i][j+4..j+7]               */
        vmovupd (%rdx),     %ymm4       /* B[i][j..j+3]                 */
        vmovupd 32(%rdx),   %ymm5       /* B[i][j+4..j+7]               */
        vmovupd (%rax),     %ymm6       /* x[j..j+3]                    */
        vmovupd 32(%rax),   %ymm7       /* x[j+4..j+7]                  */
        vmulpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm3, %ymm3
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm8,  %ymm8
        vaddpd  %ymm3, %ymm9,  %ymm9
        vaddpd  %ymm4, %ymm10, %ymm10
        vaddpd  %ymm5, %ymm11, %ymm11
        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %rax
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lmain

.Lrest:                                 /* 0..7 elements left           */
        cmpq    $4, %rdi
        jb      .Lscal
        vmovupd (%rsi),   %ymm2         /* 4 extra elements             */
        vmovupd (%rdx),   %ymm4
        vmovupd (%rax),   %ymm6
        vmulpd  %ymm6, %ymm2,  %ymm2
        vmulpd  %ymm6, %ymm4,  %ymm4
        vaddpd  %ymm2, %ymm8,  %ymm8
        vaddpd  %ymm4, %ymm10, %ymm10
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rdi

        .p2align 4
.Lscal:
        testq   %rdi, %rdi
        jz      .Lsum
.Lsloop:                                /* 0..3 elements, scalar        */
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm4
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm6, %xmm2,  %xmm2
        vmulsd  %xmm6, %xmm4,  %xmm4
        vaddsd  %xmm2, %xmm12, %xmm12
        vaddsd  %xmm4, %xmm13, %xmm13
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rax
        decq    %rdi
        jnz     .Lsloop

.Lsum:
        /* horizontal reduction of the A accumulators -> xmm8 = (A*x)[i] */
        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm2
        vaddpd  %xmm2, %xmm8, %xmm8
        vmovhlps %xmm8, %xmm8, %xmm2
        vaddsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm12, %xmm8, %xmm8     /* + scalar tail                */

        /* horizontal reduction of the B accumulators -> xmm10 = (B*x)[i] */
        vaddpd  %ymm11, %ymm10, %ymm10
        vextractf128 $1, %ymm10, %xmm2
        vaddpd  %xmm2, %xmm10, %xmm10
        vmovhlps %xmm10, %xmm10, %xmm2
        vaddsd  %xmm2, %xmm10, %xmm10
        vaddsd  %xmm13, %xmm10, %xmm10   /* + scalar tail                */

        vmovsd  %xmm8, (%rcx)            /* tmp[i] = (A*x)[i]            */
        vmulsd  %xmm0, %xmm8,  %xmm8     /* alpha * (A*x)[i]             */
        vmulsd  %xmm1, %xmm10, %xmm10    /* beta  * (B*x)[i]             */
        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  %xmm8, (%r9)             /* y[i]                          */

        addq    %r11, %rsi               /* next row of A                */
        addq    %r11, %rdx               /* next row of B                */
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r13
        jnz     .Lrow

        popq    %r13
        popq    %r12
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
