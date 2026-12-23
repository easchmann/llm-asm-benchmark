/*
 * gemver - General Matrix Vector multiplication with rank-2 update
 * 
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Computes:
 *   A <- A + u1*v1^T + u2*v2^T
 *   x <- x + beta*A^T*y + z
 *   w <- w + alpha*A*x
 *
 * SSE2 implementation (128-bit vectors, 2 doubles per iteration)
 */

.text
.global gemver
.type gemver, @function

gemver:
    /* ============================================================
     * PROLOGUE
     * ============================================================ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* After 6 pushes, stack args are at:
     *   8*6 = 48 bytes above original %rsp
     *   w:  48 + 8  = 56(%rsp)
     *   x:  48 + 16 = 64(%rsp)
     *   y:  48 + 24 = 72(%rsp)
     *   z:  48 + 32 = 80(%rsp)
     */
    movq    56(%rsp), %r13        /* w */
    movq    64(%rsp), %r14        /* x */
    movq    72(%rsp), %r15        /* y */
    movq    80(%rsp), %rbp        /* z */

    movq    %rdi, %rbx            /* n -> rbx (callee-saved loop bound) */
    movq    %rsi, %r12            /* A -> r12 (callee-saved base) */
    movq    %rcx, %rdi            /* v1 -> rdi (free rcx) */
    /* rdx = u1 (keep) */
    /* r8  = u2 (keep) */
    /* r9  = v2 (keep) */

    leaq    (,%rbx,8), %r10       /* row_stride = n * 8 (bytes) */
    movapd  %xmm0, %xmm4          /* preserve alpha in xmm4 */
    /* beta stays in xmm1 */

    /* ============================================================
     * STEP 1: A <- A + u1*v1^T + u2*v2^T
     * Outer loop over i (rows)
     * ============================================================ */
    xorl    %r11d, %r11d          /* i = 0 */
.Lstep1_outer:
    /* Load u1[i] and u2[i] */
    movsd   (%rdx,%r11,8), %xmm2  /* u1[i] */
    movsd   (%r8,%r11,8), %xmm3   /* u2[i] */

    /* Broadcast u1[i] to xmm0, u2[i] to xmm1 (SSE2: shufpd $0) */
    shufpd  $0, %xmm2, %xmm2      /* broadcast u1[i] to both slots */
    shufpd  $0, %xmm3, %xmm3      /* broadcast u2[i] to both slots */
    movapd  %xmm2, %xmm0          /* xmm0 = u1[i] broadcast */
    movapd  %xmm3, %xmm1          /* xmm1 = u2[i] broadcast */

    /* row_base = A + i * row_stride */
    imulq   %r10, %r11, %rax
    addq    %r12, %rax            /* rax = A + i*n*8 */

    /* Vector loop: j = 0, 2, 4, ... while j <= n-2 */
    movq    %rbx, %rcx
    shrq    $1, %rcx              /* vec_count = n / 2 */
    testq   %rcx, %rcx
    jz      .Lstep1_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep1_vec:
    movupd  (%rdi,%rsi), %xmm5    /* v1[j..j+1] */
    movupd  (%r9,%rsi), %xmm6     /* v2[j..j+1] */
    mulpd   %xmm0, %xmm5          /* u1[i] * v1 */
    mulpd   %xmm1, %xmm6          /* u2[i] * v2 */
    addpd   %xmm6, %xmm5          /* rank-2 update */
    movupd  (%rax,%rsi), %xmm6    /* load A[i][j..j+1] */
    addpd   %xmm5, %xmm6
    movupd  %xmm6, (%rax,%rsi)    /* store */
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lstep1_vec

    /* Scalar remainder: j = vec_count*2 ... n-1 */
.Lstep1_scalar:
    movq    %rbx, %rcx
    andq    $1, %rcx              /* rem = n % 2 */
    jz      .Lstep1_next_i
.Lstep1_sca:
    movsd   (%rdi,%rsi), %xmm5    /* v1[j] */
    movsd   (%r9,%rsi), %xmm6     /* v2[j] */
    mulsd   %xmm2, %xmm5          /* u1[i] * v1[j] */
    mulsd   %xmm3, %xmm6          /* u2[i] * v2[j] */
    addsd   %xmm6, %xmm5
    movsd   (%rax,%rsi), %xmm6    /* A[i][j] */
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rax,%rsi)    /* store */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep1_sca

.Lstep1_next_i:
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lstep1_outer

    /* ============================================================
     * STEP 2: x <- x + beta * A^T * y
     * Outer loop over j (columns of A, rows of A^T)
     * ============================================================ */
    xorl    %r11d, %r11d          /* j = 0 */
.Lstep2_outer:
    /* factor = beta * y[j] */
    movsd   (%r15,%r11,8), %xmm2  /* y[j] */
    mulsd   %xmm1, %xmm2          /* beta * y[j] */
    /* Broadcast factor to xmm0 */
    shufpd  $0, %xmm2, %xmm0      /* xmm0 = factor broadcast */

    /* row_base = A + j * row_stride (A[j][*]) */
    imulq   %r10, %r11, %rax
    addq    %r12, %rax            /* rax = A + j*n*8 */

    /* Vector loop: i = 0, 2, 4, ... while i <= n-2 */
    movq    %rbx, %rcx
    shrq    $1, %rcx              /* vec_count = n / 2 */
    testq   %rcx, %rcx
    jz      .Lstep2_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep2_vec:
    movupd  (%r14,%rsi), %xmm5    /* x[i..i+1] */
    movupd  (%rax,%rsi), %xmm6    /* A[j][i..i+1] */
    mulpd   %xmm0, %xmm6          /* factor * A[j][i..i+1] */
    addpd   %xmm6, %xmm5
    movupd  %xmm5, (%r14,%rsi)    /* store x[i..i+1] */
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lstep2_vec

    /* Scalar remainder: i = vec_count*2 ... n-1 */
.Lstep2_scalar:
    movq    %rbx, %rcx
    andq    $1, %rcx              /* rem = n % 2 */
    jz      .Lstep2_next_j
.Lstep2_sca:
    movsd   (%r14,%rsi), %xmm5    /* x[i] */
    movsd   (%rax,%rsi), %xmm6    /* A[j][i] */
    mulsd   %xmm0, %xmm6          /* factor * A[j][i] (xmm0 low = factor) */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%r14,%rsi)    /* store x[i] */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep2_sca

.Lstep2_next_j:
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lstep2_outer

    /* ------------------------------------------------------------
     * Add z to x: x <- x + z
     * ------------------------------------------------------------ */
    movq    %rbx, %rcx
    shrq    $1, %rcx              /* vec_count = n / 2 */
    testq   %rcx, %rcx
    jz      .Lstep2z_scalar
    xorl    %esi, %esi
.Lstep2z_vec:
    movupd  (%r14,%rsi), %xmm5
    movupd  (%rbp,%rsi), %xmm6
    addpd   %xmm6, %xmm5
    movupd  %xmm5, (%r14,%rsi)
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lstep2z_vec

.Lstep2z_scalar:
    movq    %rbx, %rcx
    andq    $1, %rcx
    jz      .Lstep3_outer
.Lstep2z_sca:
    movsd   (%r14,%rsi), %xmm5
    addsd   (%rbp,%rsi), %xmm5
    movsd   %xmm5, (%r14,%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep2z_sca

    /* ============================================================
     * STEP 3: w <- w + alpha * A * x
     * Outer loop over i (rows)
     * ============================================================ */
.Lstep3_outer:
    xorl    %r11d, %r11d          /* i = 0 */
.Lstep3_loop:
    /* row_base = A + i * row_stride */
    imulq   %r10, %r11, %rax
    addq    %r12, %rax            /* rax = A + i*n*8 */

    xorpd   %xmm0, %xmm0          /* accumulator = 0 (two partial sums) */

    /* Vector loop: j = 0, 2, 4, ... while j <= n-2 */
    movq    %rbx, %rcx
    shrq    $1, %rcx              /* vec_count = n / 2 */
    testq   %rcx, %rcx
    jz      .Lstep3_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep3_vec:
    movupd  (%rax,%rsi), %xmm5    /* A[i][j..j+1] */
    movupd  (%r14,%rsi), %xmm6    /* x[j..j+1] */
    mulpd   %xmm6, %xmm5
    addpd   %xmm5, %xmm0
    addq    $16, %rsi
    decq    %rcx
    jnz     .Lstep3_vec

    /* Scalar remainder: j = vec_count*2 ... n-1 */
.Lstep3_scalar:
    movq    %rbx, %rcx
    andq    $1, %rcx              /* rem = n % 2 */
    jz      .Lstep3_hsum
    xorpd   %xmm3, %xmm3          /* scalar accumulator */
.Lstep3_sca:
    movsd   (%rax,%rsi), %xmm5    /* A[i][j] */
    mulsd   (%r14,%rsi), %xmm5    /* * x[j] */
    addsd   %xmm5, %xmm3
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep3_sca
    /* Add scalar remainder to vector accumulator (low 64 bits) */
    addsd   %xmm3, %xmm0

    /* Horizontal sum of xmm0 (2 doubles -> 1 double) */
.Lstep3_hsum:
    movhlps %xmm0, %xmm1          /* move high 64 bits to low of xmm1 */
    addsd   %xmm1, %xmm0          /* sum in xmm0[63:0] */

    /* Scale by alpha and add to w[i] */
    mulsd   %xmm4, %xmm0          /* alpha * sum (xmm4 = alpha) */
    addsd   (%r13,%r11,8), %xmm0  /* + w[i] */
    movsd   %xmm0, (%r13,%r11,8)  /* store w[i] */

    incq    %r11
    cmpq    %rbx, %r11
    jl      .Lstep3_loop

    /* ============================================================
     * EPILOGUE
     * ============================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
