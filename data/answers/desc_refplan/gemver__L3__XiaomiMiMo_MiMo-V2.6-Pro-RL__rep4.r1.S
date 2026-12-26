/* gemver: x86-64, System V ABI, GNU assembler (AT&T), AVX/AVX2 (no AVX-512)
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   A : n x n, row major
 *   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x[c]    += beta * sum_r A[r][c] * y[r]     (uses updated A)
 *   3) x[c]    += z[c]
 *   4) w[i]    += alpha * sum_c A[i][c] * x[c]    (uses updated A and x)
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments moved down by 5*8 = 40 bytes */
        movq    48(%rsp), %r10              /* w */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    72(%rsp), %r12              /* z */

        subq    $32, %rsp                   /* scratch area */
        vmovsd  %xmm1, 8(%rsp)              /* keep beta in memory for broadcast */

        movq    %rdi, %r15
        andq    $-4, %r15                   /* r15 = n & -4 (vector bound) */

        /* ============================================================
           Step 1 : A += u1*v1^T + u2*v2^T
           ============================================================ */
        movq    %rsi, %r13                  /* pointer to current row of A */
        xorl    %r14d, %r14d                /* i = 0 */

.Lrow_A:
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* ymm2 = u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm3    /* ymm3 = u2[i] */

        xorl    %eax, %eax                  /* j = 0 */
        cmpq    %r15, %rax
        jae     .Ltail_A

.Lvec_A:
        vmovupd (%rcx,%rax,8), %ymm4        /* v1[j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j..] */
        vmovupd (%r13,%rax,8), %ymm5        /* A[i][j..j+3] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd (%r9,%rax,8), %ymm4         /* v2[j..j+3] */
        vmulpd  %ymm3, %ymm4, %ymm4         /* u2[i]*v2[j..] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_A

.Ltail_A:
        cmpq    %rdi, %rax
        jae     .Lnext_A
.Lsca_A:
        vmovsd  (%rcx,%rax,8), %xmm4        /* v1[j] */
        vmulsd  %xmm2, %xmm4, %xmm4         /* u1[i]*v1[j] */
        vmovsd  (%r13,%rax,8), %xmm5        /* A[i][j] */
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  (%r9,%rax,8), %xmm4         /* v2[j] */
        vmulsd  %xmm3, %xmm4, %xmm4         /* u2[i]*v2[j] */
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lsca_A

.Lnext_A:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_A

        /* ============================================================
           Step 2 : x += beta * A^T * y   (A already updated)
             for each row r: x[c..] += (beta*y[r]) * A[r][c..]
           ============================================================ */
        vbroadcastsd 8(%rsp), %ymm2         /* ymm2 = beta in every lane */
        movq    %rsi, %r13
        xorl    %r14d, %r14d                /* r = 0 */

.Lrow_B:
        vbroadcastsd (%rbx,%r14,8), %ymm3   /* y[r] broadcast */
        vmulpd  %ymm3, %ymm2, %ymm7         /* ymm7 = beta*y[r] in every lane */

        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Ltail_B

.Lvec_B:
        vmovupd (%r13,%rax,8), %ymm3        /* A[r][c..c+3] */
        vmulpd  %ymm7, %ymm3, %ymm3
        vmovupd (%r11,%rax,8), %ymm4        /* x[c..c+3] */
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_B

.Ltail_B:
        cmpq    %rdi, %rax
        jae     .Lnext_B
.Lsca_B:
        vmovsd  (%r13,%rax,8), %xmm3        /* A[r][c] */
        vmulsd  %xmm7, %xmm3, %xmm3
        vmovsd  (%r11,%rax,8), %xmm4        /* x[c] */
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lsca_B

.Lnext_B:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_B

        /* ============================================================
           Step 3 : x += z
           ============================================================ */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Ltail_C

.Lvec_C:
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd (%r12,%rax,8), %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_C

.Ltail_C:
        cmpq    %rdi, %rax
        jae     .Lstep_D
.Lsca_C:
        vmovsd  (%r11,%rax,8), %xmm2
        vmovsd  (%r12,%rax,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lsca_C

        /* ============================================================
           Step 4 : w += alpha * A * x   (A and x both up to date)
           ============================================================ */
.Lstep_D:
        movq    %rsi, %r13
        xorl    %r14d, %r14d                /* i = 0 */

.Lrow_D:
        vxorpd  %ymm2, %ymm2, %ymm2         /* 4 partial dot sums */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Ltail_D

.Lvec_D:
        vmovupd (%r13,%rax,8), %ymm3        /* A[i][j..j+3] */
        vmovupd (%r11,%rax,8), %ymm4        /* x[j..j+3] */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_D

.Ltail_D:
        /* horizontal reduction of ymm2 into xmm5[0] */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm2, %xmm5, %xmm5
        vshufpd $1, %xmm5, %xmm5, %xmm4
        vaddpd  %xmm4, %xmm5, %xmm5         /* xmm5[0] = sum of the 4 lanes */

        cmpq    %rdi, %rax
        jae     .Lfin_D
.Lsca_D:
        vmovsd  (%r13,%rax,8), %xmm3        /* A[i][j] */
        vmovsd  (%r11,%rax,8), %xmm4        /* x[j] */
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lsca_D

.Lfin_D:
        vmulsd  %xmm0, %xmm5, %xmm5         /* alpha * dot */
        vmovsd  (%r10,%r14,8), %xmm4        /* w[i] */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_D

        addq    $32, %rsp                   /* free scratch area */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
