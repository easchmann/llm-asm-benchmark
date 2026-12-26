/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 *   1) A   = A + u1*v1^T + u2*v2^T
 *   2) x   = x + beta*A^T*y + z
 *   3) w   = w + alpha*A*x
 *
 * System V AMD64 ABI registers on entry:
 *   %rdi = n, %xmm0 = alpha, %xmm1 = beta
 *   %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
 *   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
 *
 * After the 5 pushes of the prologue the stack arguments are at
 *   48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z
 * and stay there for the whole function.
 *
 * Callee-saved usage:
 *   %rbx  = row counters,  %r12 = x base,
 *   %r13  = n>>2,          %r14 = n&3,   %r15 = 8*n
 * Caller-saved scratch: %rax, %r10, %r11, %rdx, %r8, %r9, %rcx and all
 * XMM/YMM registers.
 *
 * Every inner loop of length n is split as (n>>2) vectors of 4 doubles
 * followed by (n&3) scalar leftovers.  Phase 3 uses 16-wide groups as well:
 * 16*(n>>4) + 4*((n&15)>>2) + (n&3) = n.
 *
 * Each element reproduces the reference arithmetic:
 *   A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
 *   x[j]    =  x[j] + (beta*A[i][j]) * y[i]      (per row i), then x[j] + z[j]
 *   w[i]    =  w[i] + ((alpha*A[i][j]) * x[j])   (summed over j)
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ---- prologue ------------------------------------------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- constants ------------------------------------------ */
        movq    %rdi, %r15
        salq    $3, %r15                /* r15 = 8*n  (row stride)  */
        movq    %rdi, %r13
        shrq    $2, %r13                /* r13 = n >> 2             */
        movq    %rdi, %r14
        andq    $3, %r14                /* r14 = n & 3              */

        /* =========================================================
           phase 1 :  A = A + u1*v1^T + u2*v2^T
           ========================================================= */
        movq    %rsi, %r10              /* walking pointer over A   */
        movq    %rcx, %r12              /* walking pointer over v1  */
        movq    %r9,  %rax              /* walking pointer over v2  */
        movq    %rdi, %rbx              /* row counter              */

.Lp1_row:
        vbroadcastsd (%rdx), %ymm2      /* ymm2 = u1[i]             */
        vbroadcastsd (%r8),  %ymm3      /* ymm3 = u2[i]             */

        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Lp1_tail
.Lp1_vec:
        vmovupd (%r10), %ymm4           /* A[i][j..j+3]             */
        vmovupd (%r12), %ymm5           /* v1[j..j+3]               */
        vmulpd  %ymm2, %ymm5, %ymm5     /* u1[i] * v1[j..]          */
        vaddpd  %ymm5, %ymm4, %ymm4     /* A + u1*v1                */
        vmovupd (%rax), %ymm5           /* v2[j..j+3]               */
        vmulpd  %ymm3, %ymm5, %ymm5     /* u2[i] * v2[j..]          */
        vaddpd  %ymm5, %ymm4, %ymm4     /* + u2*v2                  */
        vmovupd %ymm4, (%r10)
        addq    $32, %r10
        addq    $32, %r12
        addq    $32, %rax
        decq    %r11
        jnz     .Lp1_vec

.Lp1_tail:
        movq    %r14, %r11
        testq   %r11, %r11
        jz      .Lp1_rowend
.Lp1_tailloop:
        vmovsd  (%r10), %xmm4
        vmovsd  (%r12), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r10)
        addq    $8, %r10
        addq    $8, %r12
        addq    $8, %rax
        decq    %r11
        jnz     .Lp1_tailloop

.Lp1_rowend:
        addq    $8, %rdx                /* next u1[i+1]             */
        addq    $8, %r8                 /* next u2[i+1]             */
        movq    %rcx, %r12              /* restart v1               */
        movq    %r9,  %rax              /* restart v2               */
        decq    %rbx
        jnz     .Lp1_row

        /* =========================================================
           phase 2a :  x = x + beta*A^T*y     (i outer, j inner)
           ========================================================= */
        movq    56(%rsp), %r12          /* x base                   */
        movq    64(%rsp), %rdx          /* walking over y           */
        movq    %rsi, %r10              /* walking over A           */
        vbroadcastsd %xmm1, %ymm6       /* ymm6 = beta   (AVX2)     */
        movq    %rdi, %rbx              /* row counter              */

.Lp2_row:
        vbroadcastsd (%rdx), %ymm5      /* ymm5 = y[i]              */
        movq    %r12, %rax              /* restart x                */

        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Lp2_tail
.Lp2_vec:
        vmovupd (%r10), %ymm4           /* A[i][j..j+3]             */
        vmulpd  %ymm6, %ymm4, %ymm4     /* beta * A                 */
        vmulpd  %ymm5, %ymm4, %ymm4     /* * y[i]                   */
        vaddpd  (%rax), %ymm4, %ymm4    /* + x[j..]                 */
        vmovupd %ymm4, (%rax)
        addq    $32, %r10
        addq    $32, %rax
        decq    %r11
        jnz     .Lp2_vec

.Lp2_tail:
        movq    %r14, %r11
        testq   %r11, %r11
        jz      .Lp2_rowend
.Lp2_tailloop:
        vmovsd  (%r10), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%rax), %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %r10
        addq    $8, %rax
        decq    %r11
        jnz     .Lp2_tailloop

.Lp2_rowend:
        addq    $8, %rdx                /* next y[i+1]              */
        decq    %rbx
        jnz     .Lp2_row

        /* =========================================================
           phase 2b :  x = x + z
           ========================================================= */
        movq    %r12, %rax              /* walking over x           */
        movq    72(%rsp), %r10          /* walking over z           */

        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Lp2z_tail
.Lp2z_vec:
        vmovupd (%rax), %ymm4
        vaddpd  (%r10), %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %r10
        decq    %r11
        jnz     .Lp2z_vec

.Lp2z_tail:
        movq    %r14, %r11
        testq   %r11, %r11
        jz      .Lp3_setup
.Lp2z_tailloop:
        vmovsd  (%rax), %xmm4
        vaddsd  (%r10), %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %r10
        decq    %r11
        jnz     .Lp2z_tailloop

        /* =========================================================
           phase 3 :  w = w + alpha*A*x
           ========================================================= */
.Lp3_setup:
        movq    48(%rsp), %rdx          /* walking over w           */
        movq    %rsi, %r10              /* walking over A           */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha  (AVX2)     */

        movq    %rdi, %r13
        shrq    $4, %r13                /* r13 = n >> 4             */
        movq    %rdi, %r8
        andq    $15, %r8
        movq    %r8, %r14
        shrq    $2, %r8                 /* r8  = (n&15) >> 2        */
        andq    $3, %r14                /* r14 = n & 3              */
        movq    %rdi, %rbx              /* row counter              */

.Lp3_row:
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %xmm7,  %xmm7,  %xmm7  /* scalar tail accumulator  */
        movq    %r12, %rax              /* restart x                */

        /* 16-wide super loop */
        movq    %r13, %r11
        testq   %r11, %r11
        jz      .Lp3_quad
.Lp3_super:
        vmovupd (%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  (%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm8, %ymm8

        vmovupd 32(%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  32(%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm9, %ymm9

        vmovupd 64(%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  64(%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm10, %ymm10

        vmovupd 96(%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  96(%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm11, %ymm11

        addq    $128, %r10
        addq    $128, %rax
        decq    %r11
        jnz     .Lp3_super

        /* remaining groups of 4 */
.Lp3_quad:
        movq    %r8, %r11
        testq   %r11, %r11
        jz      .Lp3_tail
.Lp3_quadloop:
        vmovupd (%r10), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  (%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm8, %ymm8
        addq    $32, %r10
        addq    $32, %rax
        decq    %r11
        jnz     .Lp3_quadloop

        /* scalar leftovers */
.Lp3_tail:
        movq    %r14, %r11
        testq   %r11, %r11
        jz      .Lp3_reduce
.Lp3_tailloop:
        vmovsd  (%r10), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmulsd  (%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        addq    $8, %r10
        addq    $8, %rax
        decq    %r11
        jnz     .Lp3_tailloop

        /* horizontal reduction and w[i] update */
.Lp3_reduce:
        vaddpd      %ymm9,  %ymm8,  %ymm8
        vaddpd      %ymm11, %ymm10, %ymm10
        vaddpd      %ymm10, %ymm8,  %ymm8
        vextractf128 $1, %ymm8, %xmm9
        vaddpd      %xmm9, %xmm8, %xmm8      /* xmm8 = [p0, p1]    */
        vunpckhpd   %xmm8, %xmm8, %xmm9     /* xmm9 = [p1, p1]    */
        vaddsd      %xmm8, %xmm7, %xmm7
        vaddsd      %xmm9, %xmm7, %xmm7
        vaddsd      (%rdx), %xmm7, %xmm7     /* w[i] + sum         */
        vmovsd      %xmm7, (%rdx)
        addq    $8, %rdx                     /* next w[i+1]        */
        decq    %rbx
        jnz     .Lp3_row

        /* ---- epilogue ------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .section .note.GNU-stack,"",@progbits
