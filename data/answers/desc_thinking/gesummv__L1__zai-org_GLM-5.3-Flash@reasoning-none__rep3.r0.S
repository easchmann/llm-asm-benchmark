/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * For every row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * System V AMD64 argument placement:
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1   A -> %rsi
 *   B -> %rdx   tmp   -> %rcx    x    -> %r8     y -> %r9
 *
 * A and B are row-major n x n; tmp, x, y have n elements.
 * Uses only AVX (VEX.128 / VEX.256) instructions; no AVX-512, no function calls.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    pushq   %rbx                       /* callee-saved scratch register */
    movq    %rdi, %r10
    andq    $-8, %r10                  /* %r10 = n & ~7 : limit of the 8-wide loop */
    movq    %rdi, %rbx
    andq    $-4, %rbx                  /* %rbx = n & ~3 : limit for one extra 4-wide block */
    movq    %rdi, %r11                 /* %r11 = remaining-row counter */
    testq   %r11, %r11
    jz      .Ldone                     /* defensive exit for n == 0 (spec guarantees n >= 1) */

    /* ---------------- outer row loop ---------------- */
.Lrow_loop:
    vxorpd  %ymm4, %ymm4, %ymm4        /* accA0 = 0 */
    vxorpd  %ymm5, %ymm5, %ymm5        /* accB0 = 0 */
    vxorpd  %ymm6, %ymm6, %ymm6        /* accA1 = 0 */
    vxorpd  %ymm7, %ymm7, %ymm7        /* accB1 = 0 */
    vxorpd  %xmm8, %xmm8, %xmm8        /* scalar-tail accumulator (A) */
    vxorpd  %xmm9, %xmm9, %xmm9        /* scalar-tail accumulator (B) */
    xorl    %eax, %eax                 /* j = 0 : element index within the row */
    cmpq    %r10, %rax
    jae     .Lleft4

    .p2align 4
.Lvec8:                                /* two 4-wide blocks per iteration: j .. j+7 */
    vmovupd (%rsi,%rax,8),   %ymm2     /* A[i][j .. j+3] */
    vmulpd  (%r8,%rax,8),    %ymm2, %ymm2   /* * x[j .. j+3] */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rdx,%rax,8),   %ymm2     /* B[i][j .. j+3] */
    vmulpd  (%r8,%rax,8),    %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmovupd 32(%rsi,%rax,8),  %ymm2    /* A[i][j+4 .. j+7] */
    vmulpd  32(%r8,%rax,8),   %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 32(%rdx,%rax,8),  %ymm2    /* B[i][j+4 .. j+7] */
    vmulpd  32(%r8,%rax,8),   %ymm2, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .Lvec8

.Lleft4:                               /* one extra 4-wide block when (n & 7) >= 4 */
    cmpq    %rbx, %rax
    jae     .Ltail
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  (%r8,%rax,8),  %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%r8,%rax,8),  %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $4, %rax

.Ltail:                                /* remaining 0..3 elements, scalar */
    cmpq    %rdi, %rax
    jae     .Lrow_end
    vmovsd  (%rsi,%rax,8), %xmm2        /* A[i][j] */
    vmulsd  (%r8,%rax,8),  %xmm2, %xmm2 /* * x[j] */
    vaddsd  %xmm2, %xmm8, %xmm8
    vmovsd  (%rdx,%rax,8), %xmm2        /* B[i][j] */
    vmulsd  (%r8,%rax,8),  %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    incq    %rax
    jmp     .Ltail

.Lrow_end:
    /* horizontal reduction of accA -> tmp[i] */
    vaddpd  %ymm4, %ymm6, %ymm6         /* accA = accA0 + accA1 */
    vextractf128 $1, %ymm6, %xmm2       /* high lane pair (c2, c3) */
    vaddpd  %xmm6, %xmm2, %xmm2         /* (c0+c2, c1+c3) */
    vhaddpd %xmm2, %xmm2, %xmm2         /* both lanes = vector sum of the row */
    vaddsd  %xmm8, %xmm2, %xmm2         /* add scalar-tail contribution */
    vmovsd  %xmm2, (%rcx)               /* tmp[i] = sum_j A[i][j]*x[j] */
    /* horizontal reduction of accB */
    vaddpd  %ymm5, %ymm7, %ymm7         /* accB = accB0 + accB1 */
    vextractf128 $1, %ymm7, %xmm3
    vaddpd  %xmm7, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm9, %xmm3, %xmm3         /* sum_j B[i][j]*x[j] */
    /* y[i] = alpha * tmp[i] + beta * sumB */
    vmulsd  %xmm1, %xmm3, %xmm3         /* * beta */
    vmulsd  %xmm0, %xmm2, %xmm2         /* * alpha */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)                /* y[i] */
    /* advance pointers to the next row */
    addq    $8, %rcx                    /* tmp++ */
    addq    $8, %r9                     /* y++ */
    movq    %rdi, %rax
    shlq    $3, %rax                    /* row stride = 8*n bytes */
    addq    %rax, %rsi                  /* next row of A */
    addq    %rax, %rdx                  /* next row of B */
    decq    %r11
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
