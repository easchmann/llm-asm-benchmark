/*  gemver (x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax)

    void gemver(long n, double alpha, double beta, double *A,
                const double *u1, const double *v1,
                const double *u2, const double *v2,
                double *w, double *x, const double *y, const double *z);

    Register map at entry:
        rdi = n          rsi = A         rdx = u1   rcx = v1
        r8  = u2         r9  = v2        xmm0 = alpha  xmm1 = beta
        stack: 8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z

    6 registers are pushed (48 bytes), hence after the prologue the
    stack arguments live at 56(%rsp) = w, 64(%rsp) = x,
    72(%rsp) = y, 80(%rsp) = z. rsp is never touched again.

    All floating point work uses plain vmul*/vadd* (no FMA, no
    reassociation) and every accumulator receives its terms in
    strictly increasing j order, so the results match the scalar C
    source bit for bit. Nothing is ever read or written outside of
    the exact array bounds. */

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* r15 = n                     */
    movq    %rsi, %r14              /* r14 = A                     */
    /* xmm0 = alpha, xmm1 = beta : never written                    */

    leaq    0(,%r15,8), %rax        /* rax = 8*n  (row stride of A) */
    movq    %r15, %r11
    shrq    $2, %r11                /* r11 = q = n / 4              */
    movq    %r15, %r10
    andq    $3, %r10                /* r10 = r = n % 4              */

    /* ============================================================
       Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
       ============================================================ */
    movq    %rdx, %r12              /* u1                           */
    movq    %r8,  %r13              /* u2                           */
    movq    %r14, %rbx              /* A row pointer                */
    movq    %r15, %rbp              /* rows left                    */

.L_ph1_row:
    vmovsd  (%r12), %xmm2
    vbroadcastsd %xmm2, %ymm2       /* u1[i] broadcast              */
    vmovsd  (%r13), %xmm3
    vbroadcastsd %xmm3, %ymm3       /* u2[i] broadcast              */

    testq   %r11, %r11
    jz      .L_ph1_tail
    xorq    %rdi, %rdi              /* byte offset of j             */
    movq    %r11, %rsi              /* vector iterations            */
.L_ph1_vec:
    vmovupd (%rbx,%rdi), %ymm4      /* A[i][j..]                    */
    vmovupd (%rcx,%rdi), %ymm5      /* v1[j..]                      */
    vmulpd  %ymm2, %ymm5, %ymm5     /* u1[i]*v1                     */
    vaddpd  %ymm4, %ymm5, %ymm4     /* A + u1*v1                    */
    vmovupd (%r9,%rdi), %ymm6       /* v2[j..]                      */
    vmulpd  %ymm3, %ymm6, %ymm6     /* u2[i]*v2                     */
    vaddpd  %ymm4, %ymm6, %ymm4     /* (A + u1*v1) + u2*v2          */
    vmovupd %ymm4, (%rbx,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .L_ph1_vec

.L_ph1_tail:
    testq   %r10, %r10
    jz      .L_ph1_next
    movq    %r11, %rdi
    shlq    $5, %rdi                /* byte offset 32*q             */
    movq    %r10, %rsi
.L_ph1_sca:
    vmovsd  (%rbx,%rdi), %xmm4
    vmovsd  (%rcx,%rdi), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  (%r9,%rdi), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vmovsd  %xmm4, (%rbx,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .L_ph1_sca

.L_ph1_next:
    addq    %rax, %rbx              /* next row of A                */
    addq    $8, %r12                /* u1++                         */
    addq    $8, %r13                /* u2++                         */
    decq    %rbp
    jnz     .L_ph1_row

    /* ============================================================
       Phase 2:  x[i] += beta * A[j][i] * y[j]
       (outer loop over j, inner over i: each x[i] still accumulates
        its terms in ascending j order)
       ============================================================ */
    vbroadcastsd %xmm1, %ymm2       /* beta broadcast               */
    movq    72(%rsp), %r12          /* y                            */
    movq    64(%rsp), %r13          /* x                            */
    movq    %r14, %rbx              /* A row pointer (over j)       */
    movq    %r15, %rbp              /* j counter                    */

.L_ph2_row:
    vmovsd  (%r12), %xmm3
    vbroadcastsd %xmm3, %ymm3       /* y[j] broadcast               */

    testq   %r11, %r11
    jz      .L_ph2_tail
    xorq    %rdi, %rdi
    movq    %r11, %rsi
.L_ph2_vec:
    vmovupd (%rbx,%rdi), %ymm4      /* A[j][i..]                    */
    vmulpd  %ymm2, %ymm4, %ymm4     /* beta * A                     */
    vmulpd  %ymm3, %ymm4, %ymm4     /* * y[j]                       */
    vaddpd  (%r13,%rdi), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .L_ph2_vec

.L_ph2_tail:
    testq   %r10, %r10
    jz      .L_ph2_next
    movq    %r11, %rdi
    shlq    $5, %rdi
    movq    %r10, %rsi
.L_ph2_sca:
    vmovsd  (%rbx,%rdi), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     /* beta * A                     */
    vmulsd  %xmm3, %xmm4, %xmm4     /* * y[j]                       */
    vaddsd  (%r13,%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .L_ph2_sca

.L_ph2_next:
    addq    %rax, %rbx
    addq    $8, %r12
    decq    %rbp
    jnz     .L_ph2_row

    /* ============================================================
       Phase 3:  x[i] += z[i]
       ============================================================ */
    movq    64(%rsp), %r12          /* x                            */
    movq    80(%rsp), %r13          /* z                            */

    testq   %r11, %r11
    jz      .L_ph3_tail
    xorq    %rdi, %rdi
    movq    %r11, %rsi
.L_ph3_vec:
    vmovupd (%r12,%rdi), %ymm2
    vaddpd  (%r13,%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdi)
    addq    $32, %rdi
    decq    %rsi
    jnz     .L_ph3_vec

.L_ph3_tail:
    testq   %r10, %r10
    jz      .L_ph4
    movq    %r11, %rdi
    shlq    $5, %rdi
    movq    %r10, %rsi
.L_ph3_sca:
    vmovsd  (%r13,%rdi), %xmm2
    vaddsd  (%r12,%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .L_ph3_sca

    /* ============================================================
       Phase 4:  w[i] += alpha * A[i][j] * x[j]
       The summation over j has to keep its ascending order, so the
       vectorisation runs across 4 rows at a time while j stays a
       sequential chain per row.  1..3 leftover rows use the scalar
       chain.
       ============================================================ */
.L_ph4:
    vbroadcastsd %xmm0, %ymm2       /* alpha broadcast              */
    movq    64(%rsp), %r12          /* x                            */
    movq    56(%rsp), %rbp          /* w pointer                    */
    movq    %r14, %rbx              /* A row pointer                */
    movq    %r11, %rsi              /* blocks of 4 rows             */
    testq   %rsi, %rsi
    jz      .L_ph4_tail

.L_ph4_blk:
    leaq    (%rbx,%rax), %rcx       /* row i0+1                     */
    leaq    (%rcx,%rax), %rdx       /* row i0+2                     */
    leaq    (%rdx,%rax), %r8        /* row i0+3                     */

    vmovupd (%rbp), %ymm4           /* w[i0..i0+3]                  */
    xorq    %rdi, %rdi              /* 8*j                          */
    movq    %r15, %r9               /* j counter                    */
.L_ph4_j:
    vmovsd  (%rbx,%rdi), %xmm5      /* A[i0  ][j]                   */
    vmovsd  (%rcx,%rdi), %xmm6      /* A[i0+1][j]                   */
    vmovsd  (%rdx,%rdi), %xmm7      /* A[i0+2][j]                   */
    vmovsd  (%r8,%rdi), %xmm8       /* A[i0+3][j]                   */
    vunpcklpd %ymm6, %ymm5, %ymm5   /* [a0, a1]                     */
    vunpcklpd %ymm8, %ymm7, %ymm7   /* [a2, a3]                     */
    vinsertf128 $1, %xmm7, %ymm5, %ymm5 /* [a0, a1, a2, a3]          */
    vmulpd  %ymm2, %ymm5, %ymm5     /* alpha * A                    */
    vmovsd  (%r12,%rdi), %xmm6      /* x[j]                         */
    vbroadcastsd %xmm6, %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5     /* * x[j]                       */
    vaddpd  %ymm4, %ymm5, %ymm4
    addq    $8, %rdi
    decq    %r9
    jnz     .L_ph4_j

    vmovupd %ymm4, (%rbp)
    leaq    (%rbx,%rax,4), %rbx     /* next block of rows           */
    addq    $32, %rbp               /* next block of w              */
    decq    %rsi
    jnz     .L_ph4_blk

.L_ph4_tail:
    testq   %r10, %r10
    jz      .L_done

.L_ph4_trow:
    vmovsd  (%rbp), %xmm4           /* w[i] running sum             */
    xorq    %rdi, %rdi
    movq    %r15, %r9
.L_ph4_tj:
    vmovsd  (%rbx,%rdi), %xmm5      /* A[i][j]                      */
    vmulsd  %xmm0, %xmm5, %xmm5     /* alpha * A                    */
    vmulsd  (%r12,%rdi), %xmm5, %xmm5 /* * x[j]                     */
    vaddsd  %xmm4, %xmm5, %xmm4
    addq    $8, %rdi
    decq    %r9
    jnz     .L_ph4_tj

    vmovsd  %xmm4, (%rbp)
    addq    %rax, %rbx              /* next row of A                */
    addq    $8, %rbp                /* next element of w            */
    decq    %r10
    jnz     .L_ph4_trow

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
