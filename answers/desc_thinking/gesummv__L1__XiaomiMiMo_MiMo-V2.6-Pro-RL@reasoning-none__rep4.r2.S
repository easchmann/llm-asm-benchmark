/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n = rdi, alpha = xmm0, beta = xmm1,
 *   A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
 *
 * Computes for each row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 */

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx           /* callee-saved */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save scalar params and pointers on stack */
    subq    $64, %rsp
    movsd   %xmm0, 0(%rsp)     /* alpha */
    movsd   %xmm1, 8(%rsp)     /* beta */
    movq    %rdi, 16(%rsp)     /* n */
    movq    %rsi, 24(%rsp)     /* A */
    movq    %rdx, 32(%rsp)     /* B */
    movq    %rcx, 40(%rsp)     /* tmp */
    movq    %r8,  48(%rsp)     /* x   */
    movq    %r9,  56(%rsp)     /* y   */

    xorq    %r12, %r12         /* i = 0 */
.Louter:
    movq    16(%rsp), %rax
    cmpq    %r12, %rax
    jle     .Ldone

    /* Row pointer byte offset: i*n*8 */
    movq    %r12, %r13
    imulq   %rax, %r13
    shlq    $3, %r13           /* r13 = i*n*8  (byte offset into A and B) */

    movq    24(%rsp), %r14
    addq    %r13, %r14         /* r14 = &A[i][0] */
    movq    32(%rsp), %r15
    addq    %r13, %r15         /* r15 = &B[i][0] */
    movq    48(%rsp), %rcx     /* rcx = x */
    movq    40(%rsp), %r10     /* r10 = tmp */
    movq    56(%rsp), %r11     /* r11 = y */

    /* Vectorized inner loop over j = 0 .. n-1, step 4 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* sumA */
    vxorpd  %ymm1, %ymm1, %ymm1   /* sumB */

    xorq    %rbx, %rbx         /* j = 0 */
.Linner_vec:
    movq    16(%rsp), %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Linner_vec_end

    vmovupd (%r14,%rbx,8), %ymm2    /* A[i][j..j+3] */
    vmovupd (%r15,%rbx,8), %ymm3    /* B[i][j..j+3] */
    vmovupd (%rcx,%rbx,8), %ymm4    /* x[j..j+3] */
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %rbx
    jmp     .Linner_vec

.Linner_vec_end:
    /* Horizontal add ymm0 -> xmm0[0] = sumA  (use vpaddpd + extract) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0      /* xmm now: [a0+a2, a1+a3] */
    vaddsd  %xmm0, %xmm0, %xmm0      /* dummy: keep xmm0 low word stable */
    /* Build sumA manually */
    vmovsd  %xmm0, %xmm0, %xmm2      /* xmm2 = [a0+a2, a1+a3] */
    /* a0+a2 is element 0 of xmm0 */
    vmovhlps %xmm0, %xmm0, %xmm2     /* xmm2[0] = a1+a3 */
    vaddsd  %xmm2, %xmm0, %xmm2      /* xmm2[0] = (a0+a2)+(a1+a3) = sumA */
    /* xmm2 currently has sumA in low 64 bits. Keep it. */
    vmovapd %xmm2, %xmm5             /* xmm5 = sumA */

    /* Horizontal add ymm1 -> sumB */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm2      /* xmm2[0] = sumB */
    vmovapd %xmm2, %xmm6             /* xmm6 = sumB */

    /* Scalar tail for leftover j */
.Linner_scalar:
    movq    16(%rsp), %rax
    cmpq    %rbx, %rax
    jle     .Linner_done

    movsd   (%r14,%rbx,8), %xmm2
    mulsd   (%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm5

    movsd   (%r15,%rbx,8), %xmm2
    mulsd   (%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm6

    incq    %rbx
    jmp     .Linner_scalar

.Linner_done:
    /* tmp[i] = sumA (xmm5) */
    movq    %r12, %rax
    imulq   16(%rsp), %rax
    shlq    $3, %rax
    movsd   %xmm5, (%r10,%rax)

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   0(%rsp), %xmm5     /* alpha * tmp[i] */
    mulsd   8(%rsp), %xmm6     /* beta * y[i] */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%r11,%rax)

    incq    %r12
    jmp     .Louter

.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
