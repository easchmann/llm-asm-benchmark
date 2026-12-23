/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is an n x n row-major matrix.  GNU as / AT&T / System V AMD64 / Linux.
 *
 * Stack arguments after 6 pushes:
 *      w  = 56(%rsp)   x = 64(%rsp)   y = 72(%rsp)   z = 80(%rsp)
 *
 * Persistent registers:
 *      rbx = n          rbp = A        r12 = 8*n (row stride, bytes)
 *      r13 = n4 = n&~3  r14 = x        r15 = tail = n&3
 *      xmm15 = alpha    xmm14 = beta   (ymm14/ymm15 never used as ymm)
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- permanent state ---------- */
        movq    %rdi, %rbx              /* n                            */
        movq    %rsi, %rbp              /* A                            */
        movq    %rdi, %r12
        shlq    $3, %r12                /* 8*n : row stride in bytes    */
        movq    %rdi, %r13
        andq    $-4, %r13               /* n4 = n & ~3                  */
        movq    %rdi, %r15
        andq    $3, %r15                /* tail = n & 3                 */
        movq    64(%rsp), %r14          /* x                            */
        vmovapd %xmm0, %xmm15           /* alpha                        */
        vmovapd %xmm1, %xmm14           /* beta                         */

        /* ===== phase 1 : A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===== */
        movq    %rbp, %rsi              /* running A pointer            */
        movq    %rdx, %rdi              /* running u1 pointer           */
        /* %r8 : running u2 pointer (u2 base consumed)                */
        movq    %rbx, %rax
        imulq   %r12, %rax              /* 8*n*n bytes                  */
        addq    %rbp, %rax              /* end of A                     */
        .p2align 4
.Lp1_row:
        vbroadcastsd (%rdi), %ymm0      /* u1[i]                        */
        vbroadcastsd (%r8), %ymm1       /* u2[i]                        */
        movq    %rcx, %r10              /* v1 running pointer           */
        movq    %r9, %r11               /* v2 running pointer           */
        leaq    (%rsi,%r13,8), %rdx     /* end of the 4-wide region     */
        cmpq    %rdx, %rsi
        jae     .Lp1_tail
        .p2align 4
.Lp1_vec:
        vmovupd (%rsi), %ymm4
        vmovupd (%r10), %ymm2
        vmovupd (%r11), %ymm3
        vmulpd  %ymm2, %ymm0, %ymm5     /* u1*v1                        */
        vmulpd  %ymm3, %ymm1, %ymm6     /* u2*v2                        */
        vaddpd  %ymm5, %ymm4, %ymm4     /* A + u1*v1                    */
        vaddpd  %ymm6, %ymm4, %ymm4     /*     + u2*v2                  */
        vmovupd %ymm4, (%rsi)
        addq    $32, %rsi
        addq    $32, %r10
        addq    $32, %r11
        cmpq    %rdx, %rsi
        jb      .Lp1_vec
.Lp1_tail:
        movq    %r15, %rdx
        testq   %rdx, %rdx
        jz      .Lp1_rowend
        .p2align 4
.Lp1_tloop:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm0, %xmm5
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm6
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)
        addq    $8, %rsi
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .Lp1_tloop
.Lp1_rowend:
        addq    $8, %rdi
        addq    $8, %r8
        cmpq    %rax, %rsi
        jb      .Lp1_row

        /* ===== phase 2 : x[i] += beta * sum_j A[j][i]*y[j] =====
           outer-product form: per row j of A,
           t = beta*y[j] ; x[i] += t*A[j][i]                       */
        movq    72(%rsp), %rdi          /* y                          */
        movq    %rbp, %rsi              /* running A pointer          */
        leaq    (%r14,%r13,8), %r11     /* x + 8*n4 : 4-wide limit    */
        .p2align 4
.Lp2_row:
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5    /* t = beta*y[j]              */
        vbroadcastsd %xmm5, %ymm5
        movq    %r14, %r10              /* running x pointer          */
        cmpq    %r11, %r10
        jae     .Lp2_tail
        .p2align 4
.Lp2_vec:
        vmovupd (%rsi), %ymm6
        vmovupd (%r10), %ymm8
        vmulpd  %ymm5, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8
        vmovupd %ymm8, (%r10)
        addq    $32, %rsi
        addq    $32, %r10
        cmpq    %r11, %r10
        jb      .Lp2_vec
.Lp2_tail:
        movq    %r15, %rdx
        testq   %rdx, %rdx
        jz      .Lp2_rowend
        .p2align 4
.Lp2_tloop:
        vmovsd  (%rsi), %xmm6
        vmovsd  (%r10), %xmm8
        vmulsd  %xmm5, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm8, %xmm8
        vmovsd  %xmm8, (%r10)
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rdx
        jnz     .Lp2_tloop
.Lp2_rowend:
        addq    $8, %rdi                /* next y[j]                  */
        cmpq    %rax, %rsi
        jb      .Lp2_row

        /* ===== phase 3 : x[i] += z[i] ===== */
        movq    80(%rsp), %rdi          /* z                          */
        leaq    (%r14,%r13,8), %r11     /* x + 8*n4                   */
        movq    %r14, %r10
        cmpq    %r11, %r10
        jae     .Lp3_tail
        .p2align 4
.Lp3_vec:
        vmovupd (%r10), %ymm0
        vmovupd (%rdi), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        addq    $32, %rdi
        cmpq    %r11, %r10
        jb      .Lp3_vec
.Lp3_tail:
        movq    %r15, %rdx
        testq   %rdx, %rdx
        jz      .Lp3_done
        .p2align 4
.Lp3_tloop:
        vmovsd  (%r10), %xmm0
        vmovsd  (%rdi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        addq    $8, %rdi
        decq    %rdx
        jnz     .Lp3_tloop
.Lp3_done:

        /* ===== phase 4 : w[i] += alpha * sum_j A[i][j]*x[j] ===== */
        movq    56(%rsp), %rdi          /* w                          */
        movq    %rbx, %rcx
        shrq    $2, %rcx                /* n4/4 chunks                */
        andq    $3, %rcx
        shlq    $5, %rcx                /* 32 * (chunks & 3) bytes    */
        leaq    (%r14,%r13,8), %r11     /* x + 8*n4 : end of chunks   */
        movq    %r11, %r9
        subq    %rcx, %r9               /* limit of the 16-wide loop  */
        movq    %rbp, %rsi              /* running A pointer          */
        .p2align 4
.Lp4_row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r14, %r10
        cmpq    %r9, %r10
        jae     .Lp4_rem
        .p2align 4
.Lp4_vec:
        vmovupd (%rsi), %ymm4
        vmulpd  (%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm4
        vmulpd  32(%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%rsi), %ymm4
        vmulpd  64(%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%rsi), %ymm4
        vmulpd  96(%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %r10
        cmpq    %r9, %r10
        jb      .Lp4_vec
.Lp4_rem:                               /* 0 .. 3 chunks of 4 doubles */
        cmpq    %r11, %r10
        jae     .Lp4_tail
        vmovupd (%rsi), %ymm4
        vmulpd  (%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %r10
        cmpq    %r11, %r10
        jae     .Lp4_tail
        vmovupd (%rsi), %ymm4
        vmulpd  (%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $32, %rsi
        addq    $32, %r10
        cmpq    %r11, %r10
        jae     .Lp4_tail
        vmovupd (%rsi), %ymm4
        vmulpd  (%r10), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %r10
.Lp4_tail:                              /* 0 .. 3 leftover doubles    */
        vxorpd  %xmm4, %xmm4, %xmm4
        movq    %r15, %rcx
        testq   %rcx, %rcx
        jz      .Lp4_reduce
        .p2align 4
.Lp4_tloop:
        vmovsd  (%rsi), %xmm5
        vmulsd  (%r10), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        addq    $8, %rsi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp4_tloop
.Lp4_reduce:
        vaddpd  %ymm1, %ymm0, %ymm5
        vaddpd  %ymm3, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5     /* + scalar tail              */
        vmulsd  %xmm15, %xmm5, %xmm5    /* alpha * sum                */
        vaddsd  (%rdi), %xmm5, %xmm5    /* w[i] + alpha*sum           */
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        cmpq    %rax, %rsi
        jb      .Lp4_row

        /* ---------- epilogue ---------- */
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
