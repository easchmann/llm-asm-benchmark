/*
 * gemver -- PolyBench-style kernel.
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * System V AMD64 argument placement on entry (before the callee pushes):
 *   rdi = n      xmm0 = alpha   xmm1 = beta
 *   rsi = A      rdx = u1       rcx = v1      r8 = u2      r9 = v2
 *   stack args:  w = 8(%rsp)  x = 16(%rsp)  y = 24(%rsp)  z = 32(%rsp)
 * After the six pushes below, add 48 to every stack-arg offset:
 *   w = 56(%rsp)  x = 64(%rsp)  y = 72(%rsp)  z = 80(%rsp)
 *
 * Performed computation (the per-element sequence of floating-point
 * operations matches the plain scalar C formulation exactly):
 *
 *   for i,j: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j];
 *   for i,j: x[i]     = x[i] + beta * A[j*n+i] * y[j];  // x += beta*A^T*y
 *   for i  : x[i]     = x[i] + z[i];
 *   for i,j: w[i]     = w[i] + alpha * A[i*n+j] * x[j]; // w += alpha*A*x
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12                  /* r12 = n */
        movq    %rsi, %rbp                  /* rbp = row walker over A (phase 1) */
        movq    %rdx, %r10                  /* r10 = walker over u1 */
        movq    %r8,  %r11                  /* r11 = walker over u2 */
        leaq    (%rdx,%r12,8), %r8          /* r8 = u1 + n : end of phase-1 rows */

        testq   %r12, %r12
        je      .Ldone

/* ========================================================================
 * Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 * Vectorized across j within each row of A.  v1/v2 are walked with
 * pointers that restart from their bases for every row.
 * ======================================================================== */
        movq    %r12, %rbx
        shrq    $2, %rbx                    /* rbx = number of 4-wide chunks */
.Lp1_row:
        vmovsd       (%r10), %xmm2
        vbroadcastsd %xmm2, %ymm2           /* u1[i] in all lanes */
        vmovsd       (%r11), %xmm3
        vbroadcastsd %xmm3, %ymm3           /* u2[i] in all lanes */

        movq    %rcx, %r13                  /* r13 -> v1[j] */
        movq    %r9,  %r14                  /* r14 -> v2[j] */
        movq    %rbp, %rax                  /* rax -> A[i][j] */
        movq    %rbx, %rdi
        testq   %rdi, %rdi
        je      .Lp1_tail
.Lp1_vec:
        vmovupd (%rax), %ymm4               /* A[i][j..j+3] */
        vmovupd (%r13), %ymm5               /* v1[j..j+3] */
        vmulpd  %ymm2, %ymm5, %ymm5         /* u1[i]*v1[j..] */
        vaddpd  %ymm5, %ymm4, %ymm4         /* A + u1v1 */
        vmovupd (%r14), %ymm5               /* v2[j..j+3] */
        vmulpd  %ymm3, %ymm5, %ymm5         /* u2[i]*v2[j..] */
        vaddpd  %ymm5, %ymm4, %ymm4         /* (A + u1v1) + u2v2 */
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %r13
        addq    $32, %r14
        subq    $1, %rdi
        jne     .Lp1_vec
.Lp1_tail:
        movq    %r12, %rdi
        andq    $3, %rdi
        je      .Lp1_next
.Lp1_s:
        vmovsd (%rax), %xmm4
        vmovsd (%r13), %xmm5
        vmulsd %xmm2, %xmm5, %xmm5          /* u1[i]*v1[j] */
        vaddsd %xmm5, %xmm4, %xmm4
        vmovsd (%r14), %xmm5
        vmulsd %xmm3, %xmm5, %xmm5          /* u2[i]*v2[j] */
        vaddsd %xmm5, %xmm4, %xmm4
        vmovsd %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %r13
        addq    $8, %r14
        subq    $1, %rdi
        jne     .Lp1_s
.Lp1_next:
        leaq    (%rbp,%r12,8), %rbp         /* advance to next row of A */
        addq    $8, %r10
        addq    $8, %r11
        cmpq    %r8, %r10
        jne     .Lp1_row

/* ========================================================================
 * Phase 2a: x[i] += beta * A[j][i] * y[j]
 * Iterate over the rows j of A (contiguous) and vectorize across the
 * column index i.  For every i the terms are still accumulated in
 * ascending j, exactly like the C loop order.
 * ======================================================================== */
        movq    72(%rsp), %rdx              /* y */
        leaq    (%rdx,%r12,8), %rbp         /* end of y */
        movq    %rsi, %r10                  /* r10 -> A[0][0] (walks a row per j) */
        movq    64(%rsp), %rbx              /* x */
        vbroadcastsd %xmm1, %ymm1           /* beta in all lanes (low lane = beta) */

.Lp2_row:
        vmovsd       (%rdx), %xmm2
        vbroadcastsd %xmm2, %ymm2           /* y[j] in all lanes */
        movq    %r12, %r13
        shrq    $2, %r13
        movq    %rbx, %r14                  /* r14 -> x[i] */
        testq   %r13, %r13
        je      .Lp2_t
.Lp2_v:
        vmovupd (%r10), %ymm5               /* A[j][i..i+3] */
        vmulpd  %ymm1, %ymm5, %ymm5         /* beta * A[j][i..] */
        vmulpd  %ymm2, %ymm5, %ymm5         /* ... * y[j] */
        vaddpd  (%r14), %ymm5, %ymm5        /* x[i..i+3] += ... */
        vmovupd %ymm5, (%r14)
        addq    $32, %r10
        addq    $32, %r14
        subq    $1, %r13
        jne     .Lp2_v
.Lp2_t:
        movq    %r12, %r13
        andq    $3, %r13
        je      .Lp2_next
.Lp2_s:
        vmovsd (%r10), %xmm5
        vmulsd %xmm1, %xmm5, %xmm5          /* beta * A[j][i] */
        vmulsd %xmm2, %xmm5, %xmm5          /* * y[j] */
        vaddsd (%r14), %xmm5, %xmm5
        vmovsd %xmm5, (%r14)
        addq    $8, %r10
        addq    $8, %r14
        subq    $1, %r13
        jne     .Lp2_s
.Lp2_next:
        addq    $8, %rdx
        cmpq    %rbp, %rdx
        jne     .Lp2_row

/* ========================================================================
 * Phase 2b: x[i] += z[i]
 * ======================================================================== */
        movq    80(%rsp), %rcx              /* z */
        movq    %r12, %r13
        shrq    $2, %r13
        testq   %r13, %r13
        je      .Lpz_t
.Lpz_v:
        vmovupd (%rcx), %ymm5
        vaddpd  (%rbx), %ymm5, %ymm5
        vmovupd %ymm5, (%rbx)
        addq    $32, %rcx
        addq    $32, %rbx
        subq    $1, %r13
        jne     .Lpz_v
.Lpz_t:
        movq    %r12, %r13
        andq    $3, %r13
        je      .Lp3
.Lpz_s:
        vmovsd (%rcx), %xmm5
        vaddsd (%rbx), %xmm5, %xmm5
        vmovsd %xmm5, (%rbx)
        addq    $8, %rbx
        addq    $8, %rcx
        subq    $1, %r13
        jne     .Lpz_s

/* ========================================================================
 * Phase 3: w[i] += alpha * A[i][j] * x[j]
 * Process 4 rows at a time; each row owns an independent accumulation
 * chain that starts at w[i] and adds the terms in ascending j, i.e. the
 * exact sequential summation order of the C formulation (no reduction
 * reassociation).  At the end of a block the four updated values are
 * stored back to w and rsi already points at the next block.
 * ======================================================================== */
.Lp3:
        movq    56(%rsp), %rcx              /* w */
        movq    64(%rsp), %r15              /* x base */
        movq    %r12, %r13
        shrq    $2, %r13                    /* number of full 4-row blocks */
        testq   %r13, %r13
        je      .Lp3_tail_rows
.Lp3_blk:
        movq    %rsi, %r8                   /* walker: row i   */
        leaq    (%rsi,%r12,8), %r9          /* walker: row i+1 */
        leaq    (%r9, %r12,8), %r10         /* walker: row i+2 */
        leaq    (%r10,%r12,8), %r11         /* walker: row i+3 */
        movq    %r15, %rbx                  /* rbx -> x[j] */
        vmovsd  0(%rcx),  %xmm2             /* acc(i)   = w[i]   */
        vmovsd  8(%rcx),  %xmm3             /* acc(i+1) = w[i+1] */
        vmovsd  16(%rcx), %xmm4             /* acc(i+2) = w[i+2] */
        vmovsd  24(%rcx), %xmm5             /* acc(i+3) = w[i+3] */
        movq    %r12, %rdi
        testq   %rdi, %rdi
        je      .Lp3_blk_end
.Lp3_j:
        vmovsd (%rbx), %xmm6                /* x[j] */
        vmovsd (%r8),  %xmm7
        vmulsd %xmm0,  %xmm7, %xmm7         /* alpha * A[i][j] */
        vmulsd %xmm6,  %xmm7, %xmm7         /* ... * x[j] */
        vaddsd %xmm7,  %xmm2, %xmm2
        vmovsd (%r9),  %xmm7
        vmulsd %xmm0,  %xmm7, %xmm7
        vmulsd %xmm6,  %xmm7, %xmm7
        vaddsd %xmm7,  %xmm3, %xmm3
        vmovsd (%r10), %xmm7
        vmulsd %xmm0,  %xmm7, %xmm7
        vmulsd %xmm6,  %xmm7, %xmm7
        vaddsd %xmm7,  %xmm4, %xmm4
        vmovsd (%r11), %xmm7
        vmulsd %xmm0,  %xmm7, %xmm7
        vmulsd %xmm6,  %xmm7, %xmm7
        vaddsd %xmm7,  %xmm5, %xmm5
        addq    $8, %rbx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        subq    $1, %rdi
        jne     .Lp3_j
.Lp3_blk_end:
        vmovsd  %xmm2, 0(%rcx)
        vmovsd  %xmm3, 8(%rcx)
        vmovsd  %xmm4, 16(%rcx)
        vmovsd  %xmm5, 24(%rcx)
        addq    $32, %rcx
        movq    %r11, %rsi                  /* rsi = base of next 4-row block */
        subq    $1, %r13
        jne     .Lp3_blk

/* remaining rows (n % 4), one at a time, same exact sequential order */
.Lp3_tail_rows:
        movq    %r12, %r14
        andq    $3, %r14
        testq   %r14, %r14
        je      .Ldone
.Lp3_trow:
        vmovsd  (%rcx), %xmm2               /* acc = w[i] */
        movq    %r15, %rbx                  /* rbx -> x[0] */
        movq    %r12, %rdi
.Lp3_tj:
        vmovsd (%rbx), %xmm6                /* x[j] */
        vmovsd (%rsi), %xmm7                /* A[i][j] */
        vmulsd %xmm0,  %xmm7, %xmm7         /* alpha * A[i][j] */
        vmulsd %xmm6,  %xmm7, %xmm7         /* * x[j] */
        vaddsd %xmm7,  %xmm2, %xmm2
        addq    $8, %rbx
        addq    $8, %rsi                    /* advances exactly 8*n across the row */
        subq    $1, %rdi
        jne     .Lp3_tj
        vmovsd  %xmm2, (%rcx)               /* store w[i] */
        addq    $8, %rcx
        subq    $1, %r14
        jne     .Lp3_trow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
