/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *     y = alpha * A * x + beta * B * x
 *
 * System V AMD64:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A, B : n x n matrices, row-major (element (i,j) at index i*n+j)
 * tmp, x, y : length-n vectors
 *
 *   tmp[i] = (A*x)[i]
 *   y[i]   = alpha*tmp[i] + beta*(B*x)[i]
 *
 * Registers:
 *   rdi  = n (kept)
 *   r10  = rows left
 *   r11  = elements left in current row
 *   rsi  = A cursor, rdx = B cursor (they advance exactly 8*n bytes per
 *          row, so they already point at the start of the next row)
 *   rax  = x cursor, r8 = x base
 *   rcx  = tmp cursor, r9 = y cursor
 *   xmm0 = alpha, xmm1 = beta
 *   ymm8/ymm9  : A accumulators, ymm10/ymm11 : B accumulators
 *   ymm12/ymm13: scalar tail accumulators for A and B
 *
 * AVX (256 bit) with 128-bit and scalar tails; no AVX-512, no calls.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        movq    %rdi, %r10              /* r10 = rows left              */

        .p2align 4
.Lrow:
        movq    %r8, %rax               /* rax = x cursor               */
        movq    %rdi, %r11              /* r11 = elements left in row   */
        vxorpd  %ymm8,  %ymm8,  %ymm8   /* A accumulators = 0           */
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10  /* B accumulators = 0           */
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12  /* A scalar tail = 0            */
        vxorpd  %ymm13, %ymm13, %ymm13  /* B scalar tail = 0            */

        .p2align 4
.Lbig:                                  /* process 8 elements at a time */
        cmpq    $8, %r11
        jb      .Lmid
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
        subq    $8, %r11
        jmp     .Lbig

.Lmid:                                  /* up to 4 more elements        */
        cmpq    $4, %r11
        jb      .Lsca
        vmovupd (%rsi),   %ymm2
        vmovupd (%rdx),   %ymm4
        vmovupd (%rax),   %ymm6
        vmulpd  %ymm6, %ymm2,  %ymm2
        vmulpd  %ymm6, %ymm4,  %ymm4
        vaddpd  %ymm2, %ymm8,  %ymm8
        vaddpd  %ymm4, %ymm10, %ymm10
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %r11

.Lsca:                                  /* remaining 0..3 elements      */
        testq   %r11, %r11
        jz      .Lsum
.Lsloop:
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
        decq    %r11
        jnz     .Lsloop

.Lsum:
        /* horizontal reduce A accumulators -> xmm8 = (A*x)[i] */
        vaddpd  %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm2
        vaddpd  %xmm2, %xmm8, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm2
        vaddsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm12, %xmm8, %xmm8     /* + scalar tail                */

        /* horizontal reduce B accumulators -> xmm10 = (B*x)[i] */
        vaddpd  %ymm11, %ymm10, %ymm10
        vextractf128 $1, %ymm10, %xmm3
        vaddpd  %xmm3, %xmm10, %xmm10
        vunpckhpd %xmm10, %xmm10, %xmm3
        vaddsd  %xmm3, %xmm10, %xmm10
        vaddsd  %xmm13, %xmm10, %xmm10   /* + scalar tail                */

        vmovsd  %xmm8, (%rcx)            /* tmp[i] = (A*x)[i]            */

        vmulsd  %xmm8,  %xmm0, %xmm8     /* alpha * (A*x)[i]             */
        vmulsd  %xmm10, %xmm1, %xmm10    /* beta  * (B*x)[i]             */
        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  %xmm8, (%r9)             /* y[i]                          */

        addq    $8, %rcx                 /* tmp cursor                   */
        addq    $8, %r9                  /* y cursor                     */
        /* rsi / rdx already point at the start of the next rows of A and B
           because exactly n*8 bytes were consumed during the inner loops */
        decq    %r10
        jnz     .Lrow

        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
