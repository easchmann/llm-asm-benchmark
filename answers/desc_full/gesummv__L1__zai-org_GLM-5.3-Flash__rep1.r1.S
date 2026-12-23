/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Compute: for each row i
 *     tmp[i] = sum_j A[i][j]*x[j]
 *     y[i]   = sum_j B[i][j]*x[j]
 *     y[i]   = alpha*tmp[i] + beta*y[i]
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Uses only SSE2/AVX/AVX2 (no AVX-512, no FMA3).
 * All registers clobbered are caller-saved or argument registers;
 * the function is a leaf (no calls), so no stack discipline needed.
 */
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %r10              /* r10 = n */
    testq   %r10, %r10
    je      .Ldone                  /* n >= 1 guaranteed, but be safe */

    vmovapd %xmm0, %xmm14           /* xmm14 = alpha */
    vmovapd %xmm1, %xmm15           /* xmm15 = beta  */

    movq    %r10, %rax              /* rax = row counter (i) */

.Lrow:
    /* Per-row accumulators. Vector pair (ymm0,ymm1) for A*x,
       vector pair (ymm2,ymm3) for B*x, scalars for the tail. */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8     /* scalar acc for A*x tail */
    vxorpd  %xmm9, %xmm9, %xmm9     /* scalar acc for B*x tail */

    xorl    %edi, %edi              /* j = 0 */
    cmpq    $4, %r10
    jl      .Ltail                  /* skip vector loop if n < 4 (no OOB read) */
    movq    %r10, %r11
    subq    $4, %r11                /* r11 = n - 4 */

.Lvec:
    /* Process 4 elements: accA += A[i][j..j+3]*x[j..j+3]
                            accB += B[i][j..j+3]*x[j..j+3] */
    vmovupd (%r8,%rdi,8), %ymm4     /* x[j..j+3] (unaligned load) */
    vmulpd  (%rsi,%rdi,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%rdx,%rdi,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rdi
    subq    $4, %r11
    jns     .Lvec                   /* loop while remaining >= 0 */

    /* Scalar tail: at most 3 elements left (j < n). */
.Ltail:
    cmpq    %rdi, %r10              /* compare n with j */
    jle     .Lhsum                  /* done when j >= n */
    vmovsd  (%r8,%rdi,8), %xmm6     /* x[j] */
    vmulsd  (%rdx,%rdi,8), %xmm6, %xmm7   /* B[i][j]*x[j] */
    vaddsd  %xmm7, %xmm9, %xmm9
    vmulsd  (%rsi,%rdi,8), %xmm6, %xmm7   /* A[i][j]*x[j] */
    vaddsd  %xmm7, %xmm8, %xmm8
    incq    %rdi
    jmp     .Ltail

.Lhsum:
    /* Horizontal sum of vector accumulators.
       Order matters: vaddsd (VEX.128) zeroes the upper YMM half,
       so the vector lanes must be combined before folding in the
       scalar tail accumulators. */

    /* sumA = hsum(ymm0 + ymm1) + xmm8   ->  xmm2 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm2
    vaddsd  %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* both lanes = total sum */

    /* sumB = hsum(ymm2 + ymm3) + xmm9   ->  xmm3
       Use ymm3/xmm4 as scratch here so the sumA result left in
       xmm2 (low half of ymm2) is NOT mixed into sumB. */
    vaddpd  %ymm3, %ymm2, %ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm9, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     /* both lanes = total sum */

    /* tmp[i] = sumA */
    vmovsd  %xmm2, (%rcx)
    /* y[i] = alpha*sumA + beta*sumB */
    vmulsd  %xmm2, %xmm14, %xmm4
    vmulsd  %xmm3, %xmm15, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    /* Advance row pointers: A += n, B += n, tmp++, y++ */
    leaq    (%rsi,%r10,8), %rsi
    leaq    (%rdx,%r10,8), %rdx
    addq    $8, %rcx
    addq    $8, %r9

    decq    %rax
    jne     .Lrow

.Ldone:
    ret
    .size   gesummv, .-gesummv
