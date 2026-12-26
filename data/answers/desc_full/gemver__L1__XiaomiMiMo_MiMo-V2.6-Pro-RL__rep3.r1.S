/*
 * gemver  --  x86-64, System V AMD64 ABI (Linux), GNU assembler, AT&T syntax
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is stored row-major: element (i,j) is A[i*n + j].
 *
 * On entry (System V):
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   stack: w, x, y, z   (16(%rbp), 24(%rbp), 32(%rbp), 40(%rbp))
 *
 * Uses AVX / AVX2 (no AVX-512, no FMA), calls no other function.
 *
 * Arithmetic follows exactly the sequence shown in the specification,
 * i.e. for every element the operations are performed in the natural
 * order of the formulas:
 *      A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
 *      x[i]    = x[i] + beta * (sum_j A[j][i]*y[j])      (j = 0..n-1)
 *      x[i]    = x[i] + z[i]
 *      w[i]    = w[i] + alpha * (sum_j A[i][j]*x[j])     (j = 0..n-1)
 *
 * The reductions keep the j running from 0 to n-1 inside each element's
 * accumulator (when SIMD is used the SIMD lanes correspond to different
 * output elements), so each element's arithmetic matches the formulas.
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
        subq    $56, %rsp

        /* frame: 0(w) 8(x) 16(y) 24(z) 32(A) 40(alpha) 48(beta) */
        movq    16(%rbp), %rax
        movq    %rax, (%rsp)            /* w */
        movq    24(%rbp), %rax
        movq    %rax, 8(%rsp)           /* x */
        movq    32(%rbp), %rax
        movq    %rax, 16(%rsp)          /* y */
        movq    40(%rbp), %rax
        movq    %rax, 24(%rsp)          /* z */
        movsd   %xmm0, 40(%rsp)         /* alpha */
        movsd   %xmm1, 48(%rsp)         /* beta */

        movq    %rdi, %r13              /* n */
        movq    %rsi, 32(%rsp)          /* A base */
        movq    %rdx, %r14              /* u1 cursor  */
        movq    %r8,  %rbx              /* u2 cursor  */
        movq    %rcx, %r8               /* v1 base    */
        /* r9 = v2 base */

        /* ==========================================================
         * Phase 1:  A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
         * ========================================================== */
        movq    32(%rsp), %r12          /* A cursor */
        xorl    %eax, %eax              /* i = 0 */
        movq    %r13, %r10
        shrq    $2, %r10                /* n4 = n >> 2 */
        movq    %r13, %r11
        andq    $3, %r11                /* nr = n & 3 */
.Lrow1:
        vbroadcastsd (%r14), %ymm10     /* u1[i] */
        vbroadcastsd (%rbx), %ymm11     /* u2[i] */
        movq    %r8, %rdi               /* v1 cursor */
        movq    %r9, %rsi               /* v2 cursor */

        movq    %r10, %rcx
        testq   %rcx, %rcx
        jz      .Ltail1
.Lvec1:
        vmovupd (%r12), %ymm0           /* A[i][j..]   */
        vmovupd (%rdi), %ymm1           /* v1[j..]     */
        vmulpd  %ymm10, %ymm1, %ymm1    /* u1*v1       */
        vaddpd  %ymm0, %ymm1, %ymm1     /* A + u1*v1   */
        vmovupd (%rsi), %ymm2           /* v2[j..]     */
        vmulpd  %ymm11, %ymm2, %ymm2    /* u2*v2       */
        vaddpd  %ymm1, %ymm2, %ymm2     /* (A+u1v1)+u2v2 */
        vmovupd %ymm2, (%r12)
        addq    $32, %r12
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lvec1
.Ltail1:
        movq    %r11, %rdx
        testq   %rdx, %rdx
        jz      .Lnxt1
.Lscal1:
        vmovsd  (%r12), %xmm0
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm11, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12)
        addq    $8, %r12
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lscal1
.Lnxt1:
        addq    $8, %r14
        addq    $8, %rbx
        incq    %rax
        cmpq    %rax, %r13
        jne     .Lrow1

        /* ==========================================================
         * Phase 2:  x[i] += beta * sum_j A[j][i] * y[j]   (j = 0..n-1)
         *
         * 4 output indices (columns) share one Vector accumulator each,
         * the rows of A are walked contiguously (row j : A[j*n + i0..]).
         * ========================================================== */
        movq    %r13, %rbx
        shlq    $3, %rbx                /* row stride in bytes */
        movq    32(%rsp), %r12          /* A base of the column chunk */
        movq    8(%rsp),  %r11          /* x cursor                    */
        movq    16(%rsp), %r10          /* y base                      */
        vbroadcastsd 48(%rsp), %ymm13   /* beta                        */
        movq    %r13, %r14
        shrq    $2, %r14                /* number of 4-column chunks   */
        testq   %r14, %r14
        jz      .Lrem2
.Lchunk2:
        vxorpd  %ymm0, %ymm0, %ymm0     /* s[4] = 0 */
        movq    %r10, %rdi              /* y cursor */
        movq    %r12, %rsi              /* A row cursor */
        movq    %r13, %rcx              /* j = 0..n-1 */
.Lj2:
        vmovupd (%rsi), %ymm1           /* A[j][i0..i0+3] */
        vbroadcastsd (%rdi), %ymm2      /* y[j]           */
        vmulpd  %ymm2, %ymm1, %ymm1     /* t = A * y      */
        vaddpd  %ymm0, %ymm1, %ymm0     /* s += t         */
        addq    %rbx, %rsi              /* next row       */
        addq    $8, %rdi                /* next y[j]      */
        decq    %rcx
        jnz     .Lj2
        vmulpd  %ymm13, %ymm0, %ymm0    /* beta * s */
        vmovupd (%r11), %ymm1           /* x[i0..]  */
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r12
        addq    $32, %r11
        decq    %r14
        jnz     .Lchunk2
.Lrem2:
        movq    %r13, %r14
        andq    $3, %r14                /* remaining columns */
        testq   %r14, %r14
        jz      .Lend2
.Lct2:
        vxorps  %xmm0, %xmm0, %xmm0     /* s = 0 */
        movq    %r10, %rdi
        movq    %r12, %rsi
        movq    %r13, %rcx
.Ljt2:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0
        addq    %rbx, %rsi
        addq    $8, %rdi
        decq    %rcx
        jnz     .Ljt2
        vmovsd  48(%rsp), %xmm3
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%r11), %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r12
        addq    $8, %r11
        decq    %r14
        jnz     .Lct2
.Lend2:

        /* ==========================================================
         * Phase 3:  x[i] += z[i]
         * ========================================================== */
        movq    8(%rsp), %rcx           /* x cursor */
        movq    24(%rsp), %rdx          /* z cursor */
        movq    %r13, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lt3
.Lv3:
        vmovupd (%rcx), %ymm0
        vmovupd (%rdx), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jnz     .Lv3
.Lt3:
        movq    %r13, %rax
        andq    $3, %rax
        testq   %rax, %rax
        jz      .Lend3
.Ls3:
        vmovsd  (%rcx), %xmm0
        vmovsd  (%rdx), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rax
        jnz     .Ls3
.Lend3:

        /* ==========================================================
         * Phase 4:  w[i] += alpha * sum_j A[i][j] * x[j]   (j = 0..n-1)
         *
         * 4 rows are processed simultaneously (independent accumulators);
         * for each row the sum runs in increasing j order.
         * ========================================================== */
        movq    %r13, %rbx
        shlq    $3, %rbx                /* row stride in bytes */
        movq    32(%rsp), %r12          /* A base of the row chunk */
        movq    8(%rsp),  %r15          /* x base */
        movq    (%rsp),   %r14          /* w cursor */
        vmovsd  40(%rsp), %xmm7         /* alpha */
        movq    %r13, %r10
        shrq    $2, %r10                /* number of 4-row chunks */
        testq   %r10, %r10
        jz      .Ltail4
.Lchunk4:
        vxorps  %xmm0, %xmm0, %xmm0     /* s0 */
        vxorps  %xmm1, %xmm1, %xmm1     /* s1 */
        vxorps  %xmm2, %xmm2, %xmm2     /* s2 */
        vxorps  %xmm3, %xmm3, %xmm3     /* s3 */
        movq    %r12, %rdi              /* row i0   */
        leaq    (%r12,%rbx), %rsi       /* row i0+1 */
        leaq    (%r12,%rbx,2), %rdx     /* row i0+2 */
        leaq    (%rdx,%rbx), %r8        /* row i0+3 */
        movq    %r15, %r9               /* x cursor */
        movq    %r13, %rcx              /* j = 0..n-1 */
.Lj4:
        vmovsd  (%r9),  %xmm4           /* x[j] */
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm0
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm1
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm2
        vmovsd  (%r8),  %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm3
        addq    $8, %r9
        addq    %rbx, %rdi
        addq    %rbx, %rsi
        addq    %rbx, %rdx
        addq    %rbx, %r8
        decq    %rcx
        jnz     .Lj4
        /* w[i] += alpha * s[i] */
        vmulsd  %xmm7, %xmm0, %xmm0
        vmulsd  %xmm7, %xmm1, %xmm1
        vmulsd  %xmm7, %xmm2, %xmm2
        vmulsd  %xmm7, %xmm3, %xmm3
        vmovsd  (%r14), %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        vmovsd  8(%r14), %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r14)
        vmovsd  16(%r14), %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r14)
        vmovsd  24(%r14), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, 24(%r14)
        leaq    (%r12,%rbx,4), %r12     /* next 4 rows */
        addq    $32, %r14
        decq    %r10
        jnz     .Lchunk4
.Ltail4:
        movq    %r13, %r11
        andq    $3, %r11                /* remaining rows */
        testq   %r11, %r11
        jz      .Lend4
.Lrowt4:
        vxorps  %xmm0, %xmm0, %xmm0     /* s = 0 */
        movq    %r12, %rdi              /* row cursor */
        movq    %r15, %rsi              /* x cursor   */
        movq    %r13, %rcx              /* j = 0..n-1 */
.Ljt4:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm0
        addq    $8, %rsi
        addq    %rbx, %rdi
        decq    %rcx
        jnz     .Ljt4
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  (%r14), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    %rbx, %r12
        addq    $8, %r14
        decq    %r11
        jnz     .Lrowt4
.Lend4:

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
