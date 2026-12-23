/* gemver
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 * Uses AVX / SSE2 only (no AVX-512).  Calls nothing else.
 *
 * A is row-major n x n; u1, v1, u2, v2, w, x, y, z have n elements.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        /* register arguments:
         *   rdi = n,  rsi = A,  rdx = u1,  rcx = v1,  r8 = u2,  r9 = v2
         *   xmm0 = alpha,  xmm1 = beta
         * stack arguments on entry:
         *   8(%rsp) = w,  16(%rsp) = x,  24(%rsp) = y,  32(%rsp) = z
         */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* after the five pushes (40 bytes) the stack arguments moved down */
        movq    48(%rsp), %r10          /* r10 = w   */
        movq    56(%rsp), %r11          /* r11 = x   */
        movq    64(%rsp), %rbx          /* rbx = y   */
        movq    72(%rsp), %r12          /* r12 = z   */

        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & ~3 : length of the vector parts */
        vbroadcastsd %xmm1, %ymm7       /* ymm7 = beta (broadcast) */

/* =====================================================================
 * 1)  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 * ===================================================================== */
        movq    %rsi, %r13              /* r13 walks over the rows of A */
        xorq    %r14, %r14              /* i = 0 */
.L1row:
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* ymm2 = u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm5    /* ymm5 = u2[i] */

        xorq    %rax, %rax                  /* j = 0 */
        cmpq    %r15, %rax
        jae     .L1tail
.L1vec:
        vmovupd (%rcx,%rax,8), %ymm3        /* v1[j .. j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3         /* u1[i] * v1[] */
        vmovupd (%r13,%rax,8), %ymm4        /* A[i][j .. j+3] */
        vaddpd  %ymm3, %ymm4, %ymm4         /* A + u1*v1 */
        vmovupd (%r9,%rax,8), %ymm3         /* v2[j .. j+3] */
        vmulpd  %ymm5, %ymm3, %ymm3         /* u2[i] * v2[] */
        vaddpd  %ymm3, %ymm4, %ymm4         /* A + u1*v1 + u2*v2 */
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L1vec
.L1tail:
        cmpq    %rdi, %rax
        jae     .L1next
.L1tail_lp:
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%r13,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  (%r9,%rax,8), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .L1tail_lp
.L1next:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L1row

/* =====================================================================
 * 2)  x[i] += sum_j beta * A[j][i] * y[j]
 *     performed row-wise over A: for every row r:
 *         t = beta * y[r];   x[c] += t * A[r][c]
 * ===================================================================== */
        movq    %rsi, %r13
        xorq    %r14, %r14                  /* r = 0 */
.L2row:
        vbroadcastsd (%rbx,%r14,8), %ymm3   /* y[r] */
        vmulpd  %ymm7, %ymm3, %ymm3         /* t = beta * y[r] */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L2tail
.L2vec:
        vmovupd (%r13,%rax,8), %ymm4        /* A[r][*] */
        vmulpd  %ymm3, %ymm4, %ymm4         /* t * A[r][*] */
        vmovupd (%r11,%rax,8), %ymm5        /* x[*] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L2vec
.L2tail:
        cmpq    %rdi, %rax
        jae     .L2next
.L2tail_lp:
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%r11,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .L2tail_lp
.L2next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L2row

/* =====================================================================
 * 3)  x[i] += z[i]
 * ===================================================================== */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L3tail
.L3vec:
        vmovupd (%r11,%rax,8), %ymm3
        vmovupd (%r12,%rax,8), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L3vec
.L3tail:
        cmpq    %rdi, %rax
        jae     .L3done
.L3tail_lp:
        vmovsd  (%r11,%rax,8), %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .L3tail_lp
.L3done:

/* =====================================================================
 * 4)  w[i] += alpha * sum_j A[i][j] * x[j]
 * ===================================================================== */
        movq    %rsi, %r13
        xorq    %r14, %r14                  /* i = 0 */
.L4row:
        vxorpd  %ymm3, %ymm3, %ymm3         /* vector accumulator */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L4tail
.L4vec:
        vmovupd (%r13,%rax,8), %ymm4        /* A[i][j .. j+3] */
        vmovupd (%r11,%rax,8), %ymm5        /* x[j .. j+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L4vec
.L4tail:
        vxorpd  %xmm6, %xmm6, %xmm6         /* scalar tail accumulator */
        cmpq    %rdi, %rax
        jae     .L4reduce
.L4tail_lp:
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r11,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        incq    %rax
        cmpq    %rdi, %rax
        jb      .L4tail_lp
.L4reduce:
        /* merge the scalar tail (lane 0 of ymm6) into the vector sum */
        vaddpd  %ymm6, %ymm3, %ymm3
        /* horizontal reduction of the four lanes */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3         /* xmm3[0] = sum_j A[i][j]*x[j] */

        vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L4row

        /* ---- epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
