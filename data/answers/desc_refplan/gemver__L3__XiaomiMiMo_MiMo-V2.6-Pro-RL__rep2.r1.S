/*
 * gemver(long n, double alpha, double beta,
 *        double *A, const double *u1, const double *v1,
 *        const double *u2, const double *v2,
 *        double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64:
 *   n=rdi  alpha=xmm0  beta=xmm1
 *   A=rsi  u1=rdx  v1=rcx  u2=r8  v2=r9
 *   stack on entry: w=8(%rsp) x=16(%rsp) y=24(%rsp) z=32(%rsp)
 *
 * After pushing rbx,r12,r13,r14,r15 (40 bytes):
 *   w=48(%rsp) x=56(%rsp) y=64(%rsp) z=72(%rsp)
 *
 * Steps (in this exact order):
 *   1) A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
 *   2) x[c] += (beta*y[r]) * A[r][c]   for every row r  (updated A)
 *   3) x[c] += z[c]
 *   4) w[i] += alpha * dot(A[i][:], x)                 (updated x)
 *
 * Note: every 256-bit loop is *guarded before entry*, since r15 = n & -4
 * is 0 when n < 4 and the compare-after-body form would run once anyway.
 */

        .text

        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* r15 = n & -4 : number of columns handled by 256-bit vectors */
        movq    %rdi, %r15
        andq    $-4, %r15

        /* ---------------- Pass 1 : update A ---------------- */
        movq    %rsi, %r13                /* r13 = &A[i][0] */
        xorl    %r14d, %r14d              /* i = 0 */
.Lgv_r1:
        vbroadcastsd (%rdx,%r14,8), %ymm3   /* u1[i], all lanes */
        vbroadcastsd (%r8,%r14,8),  %ymm5   /* u2[i], all lanes */
        xorl    %eax, %eax                  /* j = 0 */
        cmpq    %r15, %rax
        jae     .Lgv_s1
.Lgv_v1:
        vmovupd (%r13,%rax,8), %ymm6
        vmovupd (%rcx,%rax,8), %ymm2        /* v1[j] */
        vmulpd  %ymm3, %ymm2, %ymm2         /* u1[i]*v1[j] */
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd (%r9,%rax,8),  %ymm2        /* v2[j] */
        vmulpd  %ymm5, %ymm2, %ymm2         /* u2[i]*v2[j] */
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lgv_v1
.Lgv_s1:                                    /* scalar tail */
        cmpq    %rdi, %rax
        jae     .Lgv_e1
        vmovsd  (%r13,%rax,8), %xmm6
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        vmulsd  (%r9,%rax,8),  %xmm5, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        jmp     .Lgv_s1
.Lgv_e1:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lgv_r1

        /* -------- Pass 2 : x += beta * A^T * y  (updated A) -------- */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.Lgv_r2:
        vmulsd  (%rbx,%r14,8), %xmm1, %xmm7 /* t = beta*y[r] */
        vbroadcastsd %xmm7, %ymm7
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Lgv_s2
.Lgv_v2:
        vmovupd (%r11,%rax,8), %ymm4        /* x[c] */
        vmovupd (%r13,%rax,8), %ymm6        /* A[r][c] */
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lgv_v2
.Lgv_s2:
        cmpq    %rdi, %rax
        jae     .Lgv_e2
        vmovsd  (%r11,%rax,8), %xmm4
        vmulsd  (%r13,%rax,8), %xmm7, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .Lgv_s2
.Lgv_e2:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lgv_r2

        /* ---------------- Pass 3 : x += z ---------------- */
        movq    72(%rsp), %r12              /* z */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Lgv_s3
.Lgv_v3:
        vmovupd (%r11,%rax,8), %ymm4
        vmovupd (%r12,%rax,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lgv_v3
.Lgv_s3:
        cmpq    %rdi, %rax
        jae     .Lgv_e3
        vmovsd  (%r11,%rax,8), %xmm4
        vmovsd  (%r12,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .Lgv_s3
.Lgv_e3:

        /* -------- Pass 4 : w += alpha * A * x  (updated x) -------- */
        movq    48(%rsp), %r10              /* w */
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.Lgv_r4:
        vxorpd  %ymm3, %ymm3, %ymm3         /* vector accumulator */
        vxorpd  %xmm5, %xmm5, %xmm5         /* scalar accumulator */
        xorl    %eax, %eax
        cmpq    %r15, %rax
        jae     .Lgv_s4
.Lgv_v4:
        vmovupd (%r13,%rax,8), %ymm6        /* A[i][j] */
        vmovupd (%r11,%rax,8), %ymm2        /* x[j]     */
        vmulpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lgv_v4
.Lgv_s4:
        cmpq    %rdi, %rax
        jae     .Lgv_e4
        vmovsd  (%r13,%rax,8), %xmm6
        vmulsd  (%r11,%rax,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        incq    %rax
        jmp     .Lgv_s4
.Lgv_e4:
        /* horizontal reduction of ymm3 + scalar accumulator */
        vextractf128 $1, %ymm3, %xmm2
        vaddpd  %xmm2, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm5, %xmm3, %xmm3         /* dot(A[i][:], x) */
        vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * dot */
        vmovsd  (%r10,%r14,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lgv_r4

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
