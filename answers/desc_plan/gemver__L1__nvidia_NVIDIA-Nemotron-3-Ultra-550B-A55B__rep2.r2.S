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

    leaq    (%rbx,%rbx,8), %r10   /* row_stride = n * 8 (bytes) */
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

    /* Broadcast u1[i] to ymm0 (AVX1: broadcast to xmm then widen) */
    vbroadcastsd  %xmm2, %xmm5
    vinsertf128   $1, %xmm5, %ymm0, %ymm0
    /* Broadcast u2[i] to ymm1 */
    vbroadcastsd  %xmm3, %xmm6
    vinsertf128   $1, %xmm6, %ymm1, %ymm1

    /* row_base = A + i * row_stride */
    imulq   %r10, %r11, %rax
    addq    %r12, %rax            /* rax = A + i*n*8 */

    /* Vector loop: j = 0, 4, 8, ... while j <= n-4 */
    movq    %rbx, %rcx
    shrq    $2, %rcx              /* vec_count = n / 4 */
    testq   %rcx, %rcx
    jz      .Lstep1_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep1_vec:
    vmovupd (%rdi,%rsi), %ymm2    /* v1[j..j+3] */
    vmovupd (%r9,%rsi), %ymm3     /* v2[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2   /* u1[i] * v1 */
    vmulpd  %ymm1, %ymm3, %ymm3   /* u2[i] * v2 */
    vaddpd  %ymm3, %ymm2, %ymm2   /* rank-2 update */
    vmovupd (%rax,%rsi), %ymm3    /* load A[i][j..j+3] */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rsi)    /* store */
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lstep1_vec

    /* Scalar remainder: j = vec_count*4 ... n-1 */
.Lstep1_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx              /* rem = n % 4 */
    jz      .Lstep1_next_i
.Lstep1_sca:
    movsd   (%rdi,%rsi), %xmm4    /* v1[j] */
    movsd   (%r9,%rsi), %xmm5     /* v2[j] */
    mulsd   %xmm2, %xmm4          /* u1[i] * v1[j] */
    mulsd   %xmm3, %xmm5          /* u2[i] * v2[j] */
    addsd   %xmm5, %xmm4
    movsd   (%rax,%rsi), %xmm5    /* A[i][j] */
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rax,%rsi)    /* store */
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
    /* Broadcast factor to ymm0 (AVX1) */
    vbroadcastsd  %xmm2, %xmm5
    vinsertf128   $1, %xmm5, %ymm0, %ymm0

    /* row_base = A + j * row_stride (A[j][*]) */
    imulq   %r10, %r11, %rax
    addq    %r12, %rax            /* rax = A + j*n*8 */

    /* Vector loop: i = 0, 4, 8, ... while i <= n-4 */
    movq    %rbx, %rcx
    shrq    $2, %rcx              /* vec_count = n / 4 */
    testq   %rcx, %rcx
    jz      .Lstep2_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep2_vec:
    vmovupd (%r14,%rsi), %ymm1    /* x[i..i+3] */
    vmovupd (%rax,%rsi), %ymm2    /* A[j][i..i+3] */
    vmulpd  %ymm0, %ymm2, %ymm2   /* factor * A[j][i..i+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rsi)    /* store x[i..i+3] */
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lstep2_vec

    /* Scalar remainder: i = vec_count*4 ... n-1 */
.Lstep2_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx              /* rem = n % 4 */
    jz      .Lstep2_next_j
.Lstep2_sca:
    movsd   (%r14,%rsi), %xmm3    /* x[i] */
    movsd   (%rax,%rsi), %xmm4    /* A[j][i] */
    mulsd   %xmm0, %xmm4          /* factor * A[j][i] (xmm0 low = factor) */
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r14,%rsi)    /* store x[i] */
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
    shrq    $2, %rcx              /* vec_count = n / 4 */
    testq   %rcx, %rcx
    jz      .Lstep2z_scalar
    xorl    %esi, %esi
.Lstep2z_vec:
    vmovupd (%r14,%rsi), %ymm0
    vmovupd (%rbp,%rsi), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lstep2z_vec

.Lstep2z_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lstep3_outer
.Lstep2z_sca:
    movsd   (%r14,%rsi), %xmm0
    addsd   (%rbp,%rsi), %xmm0
    movsd   %xmm0, (%r14,%rsi)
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

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */

    /* Vector loop: j = 0, 4, 8, ... while j <= n-4 */
    movq    %rbx, %rcx
    shrq    $2, %rcx              /* vec_count = n / 4 */
    testq   %rcx, %rcx
    jz      .Lstep3_scalar
    xorl    %esi, %esi            /* byte offset = 0 */
.Lstep3_vec:
    vmovupd (%rax,%rsi), %ymm1    /* A[i][j..j+3] */
    vmovupd (%r14,%rsi), %ymm2    /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lstep3_vec

    /* Scalar remainder: j = vec_count*4 ... n-1 */
.Lstep3_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx              /* rem = n % 4 */
    jz      .Lstep3_hsum
    xorpd   %xmm3, %xmm3          /* scalar accumulator */
.Lstep3_sca:
    movsd   (%rax,%rsi), %xmm4    /* A[i][j] */
    mulsd   (%r14,%rsi), %xmm4    /* * x[j] */
    addsd   %xmm4, %xmm3
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep3_sca
    /* Add scalar remainder to vector accumulator (low 60 bits) */
    addsd   %xmm3, %xmm0

    /* Horizontal sum of ymm0 (4 doubles -> 1 double) */
.Lstep3_hsum:
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vpermilpd $1, %xmm0, %xmm1        /* swap the two doubles in xmm0 -> xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0       /* final sum in xmm0[63:0] */

    /* Scale by alpha and add to w[i] */
    mulsd   %xmm4, %xmm0              /* alpha * sum (xmm4 = alpha) */
    addsd   (%r13,%r11,8), %xmm0      /* + w[i] */
    movsd   %xmm0, (%r13,%r11,8)      /* store w[i] */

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
