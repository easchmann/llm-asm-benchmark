/*
 * gemver  --  x86-64, System V AMD64 ABI (Linux), GNU assembler, AT&T syntax
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is stored row-major: (i,j) -> A[i*n + j]
 *
 * On entry:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 *   r8  = u2, r9  = v2
 *   stack: w, x, y, z  (16(%rbp), 24(%rbp), 32(%rbp), 40(%rbp))
 *
 * Uses AVX (no AVX-512, no FMA), calls no other function.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* save pointer arguments and scalars into the local frame */
        movq    16(%rbp), %rax
        movq    %rax, (%rsp)            /* w */
        movq    24(%rbp), %rax
        movq    %rax, 8(%rsp)           /* x */
        movq    32(%rbp), %rax
        movq    %rax, 16(%rsp)          /* y */
        movq    40(%rbp), %rax
        movq    %rax, 24(%rsp)          /* z */
        movq    %rsi, 32(%rsp)          /* A base */
        movsd   %xmm0, 40(%rsp)         /* alpha */
        movsd   %xmm1, 48(%rsp)         /* beta */

        movq    %rdi, %r13              /* r13 = n (kept for whole function) */

        /* ============================================================
         * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * ============================================================ */
        movq    %rsi, %r12              /* A cursor (walks the matrix) */
        movq    %rdx, %r14              /* u1 cursor */
        movq    %r8,  %r15              /* u2 cursor */
        movq    %rcx, %r8               /* v1 base (r9 = v2 base) */
        xorl    %eax, %eax              /* i = 0 */
        movq    %r13, %rdx
        shrq    $2, %rdx                /* n4 = n >> 2 */
        movq    %r13, %rcx
        andq    $3, %rcx                /* nr = n & 3 */
.Lrow1:
        vmovsd  (%r14), %xmm10          /* u1[i] */
        vbroadcastsd %xmm10, %ymm10
        vmovsd  (%r15), %xmm11          /* u2[i] */
        vbroadcastsd %xmm11, %ymm11
        movq    %r8,  %rdi              /* v1 cursor */
        movq    %r9,  %rsi              /* v2 cursor */

        movq    %rdx, %r10
        testq   %r10, %r10
        jz      .Ltail1
.Lvec1:
        vmovupd (%r12), %ymm0           /* A[i][j..] */
        vmovupd (%rdi), %ymm1           /* v1[j..]   */
        vmovupd (%rsi), %ymm2           /* v2[j..]   */
        vmulpd  %ymm10, %ymm1, %ymm1
        vmulpd  %ymm11, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r12)
        addq    $32, %r12
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %r10
        jnz     .Lvec1
.Ltail1:
        movq    %rcx, %r10
        testq   %r10, %r10
        jz      .Lnxt1
.Lscal1:
        vmovsd  (%r12), %xmm0
        vmovsd  (%rdi), %xmm1
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm10, %xmm1, %xmm1
        vmulsd  %xmm11, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        addq    $8, %r12
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r10
        jnz     .Lscal1
.Lnxt1:
        addq    $8, %r14
        addq    $8, %r15
        incq    %rax
        cmpq    %rax, %r13
        jne     .Lrow1

        /* ============================================================
         * Phase 2:  x[i] += beta * sum_j A[j][i] * y[j]
         *  -> implemented as rows of A added to x (stride-1 inner loop):
         *     x[i] += (beta*y[j]) * A[j][i]
         * ============================================================ */
        movq    32(%rsp), %r12          /* A cursor = A */
        movq    8(%rsp),  %r15          /* x base */
        movq    16(%rsp), %rdx          /* y cursor */
        vbroadcastsd 48(%rsp), %ymm12   /* beta */
        xorl    %eax, %eax              /* j = 0 */
        movq    %r13, %r8
        shrq    $2, %r8                 /* n4 */
        movq    %r13, %r9
        andq    $3, %r9                 /* nr */
.Lrow2:
        vmulsd  %xmm12, (%rdx), %xmm13  /* s = beta * y[j] */
        vbroadcastsd %xmm13, %ymm13
        movq    %r15, %r14              /* x cursor = x */

        movq    %r8, %r10
        testq   %r10, %r10
        jz      .Ltail2
.Lvec2:
        vmovupd (%r12), %ymm0           /* A[j][i..] */
        vmovupd (%r14), %ymm1           /* x[i..]    */
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r14)
        addq    $32, %r12
        addq    $32, %r14
        decq    %r10
        jnz     .Lvec2
.Ltail2:
        movq    %r9, %r10
        testq   %r10, %r10
        jz      .Lnxt2
.Lscal2:
        vmovsd  (%r12), %xmm0
        vmovsd  (%r14), %xmm1
        vmulsd  %xmm13, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14)
        addq    $8, %r12
        addq    $8, %r14
        decq    %r10
        jnz     .Lscal2
.Lnxt2:
        addq    $8, %rdx
        incq    %rax
        cmpq    %rax, %r13
        jne     .Lrow2

        /* ============================================================
         * Phase 3:  x[i] += z[i]
         * ============================================================ */
        movq    8(%rsp),  %rdx          /* x cursor */
        movq    24(%rsp), %rsi          /* z cursor */
        movq    %r13, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Ltail3
.Lvec3:
        vmovupd (%rdx), %ymm0
        vmovupd (%rsi), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %rax
        jnz     .Lvec3
.Ltail3:
        movq    %r13, %rax
        andq    $3, %rax
        testq   %rax, %rax
        jz      .Ldone3
.Lscal3:
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rax
        jnz     .Lscal3
.Ldone3:

        /* ============================================================
         * Phase 4:  w[i] += alpha * sum_j A[i][j] * x[j]
         * ============================================================ */
        movq    32(%rsp), %r12          /* A cursor = A */
        movq    8(%rsp),  %r14          /* x base */
        movq    (%rsp),   %rdx          /* w cursor */
        movq    %r13, %r8
        shrq    $4, %r8                 /* n >> 4 : 16 doubles per iteration */
        movq    %r13, %r9
        andq    $15, %r9
        shrq    $2, %r9                 /* (n & 15) >> 2 */
        movq    %r13, %rbx
        andq    $3, %rbx                /* n & 3 */
        xorl    %eax, %eax              /* i = 0 */
.Lrow4:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6
        movq    %r14, %rsi              /* x cursor = x */

        movq    %r8, %r10
        testq   %r10, %r10
        jz      .Lmid4
.Lvec4:
        vmovupd (%r12), %ymm4
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r12), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%r12), %ymm4
        vmovupd 64(%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%r12), %ymm4
        vmovupd 96(%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %r12
        addq    $128, %rsi
        decq    %r10
        jnz     .Lvec4
.Lmid4:
        movq    %r9, %r10
        testq   %r10, %r10
        jz      .Lscal4
.Lvec4b:
        vmovupd (%r12), %ymm4
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r12
        addq    $32, %rsi
        decq    %r10
        jnz     .Lvec4b
.Lscal4:
        movq    %rbx, %r10
        testq   %r10, %r10
        jz      .Lreduce4
.Lscal4b:
        vmovsd  (%r12), %xmm4
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %r12
        addq    $8, %rsi
        decq    %r10
        jnz     .Lscal4b
.Lreduce4:
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0
        vaddsd      %xmm6, %xmm0, %xmm0 /* full dot product in xmm0[0] */
        vmulsd      40(%rsp), %xmm0, %xmm0   /* alpha * dot */
        vaddsd      (%rdx), %xmm0, %xmm0     /* w[i] += ... */
        vmovsd      %xmm0, (%rdx)
        addq    $8, %rdx
        incq    %rax
        cmpq    %rax, %r13
        jne     .Lrow4

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
