    .text
    .globl  gemver
    .type   gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 * r8 = u2, r9 = v2, stack: w, x, y, z
 *
 * Register map after prologue:
 *   rdi = n            rsi = A base       rdx = u1 base
 *   rcx = v1 base      r8  = u2 base      r9  = v2 base
 *   r10 = w base       r11 = n & -4       r12 = 8*n (row stride, bytes)
 *   r13 = x base       r14 = y base       r15 = z base
 *   rbx = A row cursor rbp = inner index (elements)  rax = outer index
 *   xmm0 = alpha  xmm1/ymm1 = beta  ymm2/ymm3 = per-iter broadcasts
 *   ymm4-ymm7 = scratch, xmm3 = w accumulator (loop 4)
 */
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    leaq    (,%rdi,8), %r12         /* r12 = 8*n : row stride in bytes */
    movq    %rdi, %r11
    andq    $-4, %r11               /* r11 = n & ~3 : vector bound */

    /* ============================================================
     * Loop 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
     * row-major walk, vectorized along j (contiguous)
     * ============================================================ */
    movq    %rsi, %rbx              /* row cursor = &A[0][0] */
    xorl    %eax, %eax              /* i = 0 */
.L1_i:
    vbroadcastsd (%rdx,%rax,8), %ymm2   /* u1[i] in all lanes */
    vbroadcastsd (%r8,%rax,8),  %ymm3   /* u2[i] in all lanes */

    xorl    %ebp, %ebp              /* j = 0 */
    cmpq    %r11, %rbp
    jge     .L1_tail
    .p2align 4
.L1_vec:
    vmovupd (%rbx,%rbp,8), %ymm4        /* A[i][j..j+3] */
    vmovupd (%rcx,%rbp,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5         /* u1[i]*v1[j..] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r9,%rbp,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm5         /* u2[i]*v2[j..] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jl      .L1_vec
.L1_tail:
    cmpq    %rdi, %rbp
    jge     .L1_next
.L1_scalar:
    vmovsd  (%rbx,%rbp,8), %xmm4
    vmulsd  (%rcx,%rbp,8), %xmm2, %xmm5 /* u1[i]*v1[j] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%rbp,8), %xmm3, %xmm5  /* u2[i]*v2[j] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L1_scalar
.L1_next:
    addq    %r12, %rbx              /* next row of A */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_i

    /* ============================================================
     * Loop 2: x[i] += beta * A[j][i] * y[j]
     * i/j interchanged (bit-exact: each x[i] still gets its terms
     * in ascending j order), giving unit-stride access to A and x
     * ============================================================ */
    vbroadcastsd %xmm1, %ymm1           /* beta in all lanes (AVX2) */
    movq    %rsi, %rbx              /* row cursor = &A[j][0] */
    xorl    %eax, %eax              /* j = 0 */
.L2_j:
    vbroadcastsd (%r14,%rax,8), %ymm2   /* y[j] in all lanes */

    xorl    %ebp, %ebp              /* i = 0 */
    cmpq    %r11, %rbp
    jge     .L2_tail
    .p2align 4
.L2_vec:
    vmovupd (%rbx,%rbp,8), %ymm4        /* A[j][i..i+3] */
    vmulpd  %ymm4, %ymm1, %ymm4         /* beta * A */
    vmulpd  %ymm4, %ymm2, %ymm4         /* (beta*A) * y[j] */
    vmovupd (%r13,%rbp,8), %ymm5        /* x[i..i+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jl      .L2_vec
.L2_tail:
    cmpq    %rdi, %rbp
    jge     .L2_next
.L2_scalar:
    vmovsd  (%rbx,%rbp,8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm4         /* beta * A[j][i] */
    vmulsd  %xmm4, %xmm2, %xmm4         /* (beta*A) * y[j] */
    vmovsd  (%r13,%rbp,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L2_scalar
.L2_next:
    addq    %r12, %rbx              /* next row of A */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2_j

    /* ============================================================
     * Loop 3: x[i] += z[i]
     * ============================================================ */
    xorl    %ebp, %ebp
    cmpq    %r11, %rbp
    jge     .L3_tail
    .p2align 4
.L3_vec:
    vmovupd (%r13,%rbp,8), %ymm4
    vaddpd  (%r15,%rbp,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rbp,8)
    addq    $4, %rbp
    cmpq    %r11, %rbp
    jl      .L3_vec
.L3_tail:
    cmpq    %rdi, %rbp
    jge     .L4_setup
.L3_scalar:
    vmovsd  (%r13,%rbp,8), %xmm4
    vaddsd  (%r15,%rbp,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rbp,8)
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L3_scalar

    /* ============================================================
     * Loop 4: w[i] += alpha * A[i][j] * x[j]
     * strictly ordered accumulation into w[i]: kept scalar so the
     * addition sequence matches the C code exactly
     * ============================================================ */
.L4_setup:
    movq    %rsi, %rbx              /* row cursor = &A[0][0] */
    xorl    %eax, %eax              /* i = 0 */
.L4_i:
    vmovsd  (%r10,%rax,8), %xmm3        /* accumulator = w[i] */
    xorl    %ebp, %ebp              /* j = 0 */
    .p2align 4
.L4_j:
    vmovsd  (%rbx,%rbp,8), %xmm4        /* A[i][j] */
    vmulsd  %xmm4, %xmm0, %xmm5         /* alpha * A[i][j] */
    vmulsd  (%r13,%rbp,8), %xmm5, %xmm5 /* (alpha*A) * x[j] */
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %rbp
    cmpq    %rdi, %rbp
    jl      .L4_j
    vmovsd  %xmm3, (%r10,%rax,8)        /* store w[i] */
    addq    %r12, %rbx              /* next row of A */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
