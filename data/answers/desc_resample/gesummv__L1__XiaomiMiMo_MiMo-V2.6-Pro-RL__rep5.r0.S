/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *   for each row i:
 *       tmp[i] = sum_j A[i][j] * x[j]
 *       y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * A, B are n x n, row-major.  tmp, x, y are length-n vectors.
 * No arrays overlap.  n >= 1.
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Implementation: per row, the two dot products are computed in one pass
 * over j with 256-bit (4-double) AVX vectors, 16 doubles per unrolled
 * iteration with 4 independent accumulation chains per matrix, a
 * 4-wide tail loop and a scalar tail loop.  All loads use unaligned
 * moves so no alignment assumption is made.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* alpha -> xmm14, beta -> xmm15 (kept for the whole loop) */
        vmovapd %xmm0, %xmm14
        vmovapd %xmm1, %xmm15

        pushq   %r12
        pushq   %r13

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r12
        andq    $-16, %r12              /* r12 = n & ~15 : limit of 16-wide loop */
        movq    %rdi, %r13
        andq    $-4,  %r13              /* r13 = n & ~3  : limit of  4-wide loop */
        movq    %rdi, %r10              /* r10 = rows remaining                  */

        .p2align 4
.Lrow:
        /* clear accumulators */
        vxorpd  %ymm4,  %ymm4,  %ymm4           /* A partials  */
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8           /* B partials  */
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %xmm12, %xmm12, %xmm12          /* A scalar tail */
        vxorpd  %xmm13, %xmm13, %xmm13          /* B scalar tail */

        xorq    %r11, %r11                      /* j = 0 */

        /* ---- 16-wide block: 4 chunks of 4 doubles ---- */
        .p2align 4
.Lloop16:
        cmpq    %r12, %r11
        jge     .Lloop4

        /* chunk j+0 */
        vmovupd (%r8,%r11,8),   %ymm0
        vmovupd (%rsi,%r11,8),  %ymm1
        vmovupd (%rdx,%r11,8),  %ymm2
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8

        /* chunk j+4 */
        vmovupd 32(%r8,%r11,8),  %ymm0
        vmovupd 32(%rsi,%r11,8), %ymm1
        vmovupd 32(%rdx,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9

        /* chunk j+8 */
        vmovupd 64(%r8,%r11,8),  %ymm0
        vmovupd 64(%rsi,%r11,8), %ymm1
        vmovupd 64(%rdx,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm10, %ymm10

        /* chunk j+12 */
        vmovupd 96(%r8,%r11,8),  %ymm0
        vmovupd 96(%rsi,%r11,8), %ymm1
        vmovupd 96(%rdx,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm11, %ymm11

        addq    $16, %r11
        jmp     .Lloop16

        /* ---- 4-wide remainder ---- */
        .p2align 4
.Lloop4:
        cmpq    %r13, %r11
        jge     .Lloop1

        vmovupd (%r8,%r11,8),  %ymm0
        vmovupd (%rsi,%r11,8), %ymm1
        vmovupd (%rdx,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8

        addq    $4, %r11
        jmp     .Lloop4

        /* ---- scalar remainder (0..3 elements) ---- */
        .p2align 4
.Lloop1:
        cmpq    %rdi, %r11
        jge     .Lreduce

        vmovsd  (%r8,%r11,8),  %xmm0
        vmovsd  (%rsi,%r11,8), %xmm1
        vmovsd  (%rdx,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm12, %xmm12
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm13, %xmm13

        incq    %r11
        jmp     .Lloop1

        /* ---- horizontal reduction and final update ---- */
.Lreduce:
        /* A row sum */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        /* B row sum */
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8,  %ymm8

        /* horizontal sum of ymm4 -> xmm4 (plus scalar tail) */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd   %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5          /* xmm5 = high double, both lanes */
        vaddsd   %xmm5, %xmm4, %xmm4
        vaddsd   %xmm12, %xmm4, %xmm4           /* tmp[i] */

        /* horizontal sum of ymm8 -> xmm8 (plus scalar tail) */
        vextractf128 $1, %ymm8, %xmm6
        vaddpd   %xmm6, %xmm8, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm6
        vaddsd   %xmm6, %xmm8, %xmm8
        vaddsd   %xmm13, %xmm8, %xmm8           /* sum_j B[i][j]*x[j] */

        vmovsd   %xmm4, (%rcx)                  /* tmp[i] */
        vmulsd   %xmm14, %xmm4, %xmm0           /* alpha * tmp[i] */
        vmulsd   %xmm15, %xmm8, %xmm1           /* beta  * (B*x)[i] */
        vaddsd   %xmm1, %xmm0, %xmm0
        vmovsd   %xmm0, (%r9)                    /* y[i] */

        /* advance row pointers, next row */
        leaq    (%rsi,%rdi,8), %rsi             /* A += n */
        leaq    (%rdx,%rdi,8), %rdx             /* B += n */
        addq    $8, %rcx                        /* tmp++ */
        addq    $8, %r9                         /* y++   */
        decq    %r10
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        ret

        .size   gesummv, .-gesummv
