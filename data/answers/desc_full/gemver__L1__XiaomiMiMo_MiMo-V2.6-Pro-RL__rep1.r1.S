/*
 * gemver   --  x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 *   A    : n x n matrix, row-major          (read/modified)
 *   w, x : vectors, n elements              (read/modified)
 *   u1,v1,u2,v2,y,z : vectors, n elements   (read only)
 *   n >= 1
 *
 * Registers on entry:
 *   n     %rdi        alpha %xmm0        beta %xmm1
 *   A     %rsi        u1    %rdx         v1    %rcx
 *   u2    %r8         v2    %r9
 *   stack: 16(%rbp)=w  24(%rbp)=x  32(%rbp)=y  40(%rbp)=z
 *
 * Callee-saved registers (rbx, r12..r15, rbp) are saved and restored.
 * All FP work is done with separate multiply / add instructions (no FMA),
 * in the same order as a plain left-to-right double precision evaluation.
 * AVX2 (4 doubles per ymm), all accesses unaligned.
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                     /* callee-saved                    */
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $80, %rsp                /* local save area                 */

        /* ---- save incoming arguments ---------------------------------- */
        vmovsd  %xmm0, -48(%rbp)         /* alpha                           */
        vmovsd  %xmm1, -56(%rbp)         /* beta                            */
        movq    %rdi, -64(%rbp)          /* n                               */
        movq    %rsi, -72(%rbp)          /* A                               */
        movq    %rdx, -80(%rbp)          /* u1                              */
        movq    %rcx, -88(%rbp)          /* v1                              */
        movq    %r8,  -96(%rbp)          /* u2                              */
        movq    %r9, -104(%rbp)          /* v2                              */
        leaq    (,%rdi,8), %rax
        movq    %rax, -112(%rbp)         /* n*8 : row stride in bytes       */
        movq    %rdi, %r12               /* r12 = n  (kept throughout)      */

        /* ==============================================================
         * 1)  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
         * ============================================================= */
        movq    -72(%rbp), %r13          /* pointer to row i of A           */
        movq    -80(%rbp), %r14          /* u1                              */
        movq    -96(%rbp), %r15          /* u2                              */
        movq    %r12, %rbx               /* rows left                       */
.L1row:
        vbroadcastsd (%r14), %ymm4       /* u1[i]                           */
        vbroadcastsd (%r15), %ymm5       /* u2[i]                           */
        movq    -88(%rbp), %rdi          /* v1                              */
        movq    -104(%rbp), %rsi         /* v2                              */
        movq    %r13, %rax               /* &A[i][0]                        */
        movq    %r12, %rcx               /* columns left                    */
        cmpq    $4, %rcx
        jb      .L1tail
.L1vec:
        vmovupd (%rdi), %ymm0            /* v1[j..j+3]                      */
        vmovupd (%rsi), %ymm1            /* v2[j..j+3]                      */
        vmulpd  %ymm4, %ymm0, %ymm0      /* u1[i]*v1[j..]                   */
        vmulpd  %ymm5, %ymm1, %ymm1      /* u2[i]*v2[j..]                   */
        vmovupd (%rax), %ymm2            /* A[i][j..j+3]                    */
        vaddpd  %ymm0, %ymm2, %ymm2      /* A + t1                          */
        vaddpd  %ymm1, %ymm2, %ymm2      /* (A + t1) + t2                   */
        vmovupd %ymm2, (%rax)
        addq    $32, %rdi
        addq    $32, %rsi
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L1vec
.L1tail:
        testq   %rcx, %rcx
        jz      .L1next
.L1sca:
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        addq    $8, %rdi
        addq    $8, %rsi
        addq    $8, %rax
        decq    %rcx
        jnz     .L1sca
.L1next:
        addq    $8, %r14
        addq    $8, %r15
        addq    -112(%rbp), %r13         /* next row of A                   */
        decq    %rbx
        jnz     .L1row

        /* ==============================================================
         * 2)  x[i] += beta * sum_j A[j][i]*y[j]
         *     (8 columns at a time; each accumulator still sees j in
         *      increasing order)
         * ============================================================= */
        movq    24(%rbp), %rdx           /* x                               */
        movq    -72(%rbp), %r13          /* &A[0][i0]                       */
        movq    %r12, %rbx               /* columns left                    */
        vbroadcastsd -56(%rbp), %ymm13   /* beta                            */
        cmpq    $8, %rbx
        jb      .L2chk
.L2blk:
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        movq    %r13, %rax
        movq    32(%rbp), %r8            /* y                               */
        movq    %r12, %rcx
.L2j:
        vbroadcastsd (%r8), %ymm10       /* y[j]                            */
        vmovupd (%rax), %ymm11           /* A[j][i0..i0+3]                  */
        vmovupd 32(%rax), %ymm12         /* A[j][i0+4..i0+7]                */
        vmulpd  %ymm10, %ymm11, %ymm11
        vmulpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm11, %ymm8, %ymm8
        vaddpd  %ymm12, %ymm9, %ymm9
        addq    -112(%rbp), %rax         /* next row of A                   */
        addq    $8, %r8
        decq    %rcx
        jnz     .L2j
        vmulpd  %ymm13, %ymm8, %ymm8
        vmulpd  %ymm13, %ymm9, %ymm9
        vmovupd (%rdx), %ymm11
        vaddpd  %ymm8, %ymm11, %ymm11
        vmovupd 32(%rdx), %ymm12
        vaddpd  %ymm9, %ymm12, %ymm12
        vmovupd %ymm11, (%rdx)
        vmovupd %ymm12, 32(%rdx)
        addq    $64, %rdx
        addq    $64, %r13
        subq    $8, %rbx
        cmpq    $8, %rbx
        jae     .L2blk
.L2chk:
        testq   %rbx, %rbx
        jz      .L3start
.L2tail:
        vxorpd  %xmm0, %xmm0, %xmm0      /* sum = 0.0                       */
        movq    %r13, %rax
        movq    32(%rbp), %r8            /* y                               */
        movq    %r12, %rcx
.L2tj:
        vmovsd  (%rax), %xmm1
        vmulsd  (%r8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    -112(%rbp), %rax
        addq    $8, %r8
        decq    %rcx
        jnz     .L2tj
        vmulsd  -56(%rbp), %xmm0, %xmm0  /* beta * sum                      */
        vmovsd  (%rdx), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx
        addq    $8, %r13
        decq    %rbx
        jnz     .L2tail

        /* ==============================================================
         * 3)  x[i] += z[i]
         * ============================================================= */
.L3start:
        movq    24(%rbp), %rdx           /* x                               */
        movq    40(%rbp), %rsi           /* z                               */
        movq    %r12, %rcx
        cmpq    $4, %rcx
        jb      .L3chk
.L3vec:
        vmovupd (%rdx), %ymm0
        vmovupd (%rsi), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .L3vec
.L3chk:
        testq   %rcx, %rcx
        jz      .L4start
.L3sca:
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rcx
        jnz     .L3sca

        /* ==============================================================
         * 4)  w[i] += alpha * sum_j A[i][j]*x[j]
         *     (4 rows at a time, each sum accumulated in increasing j)
         * ============================================================= */
.L4start:
        movq    -72(%rbp), %r10          /* &A[i0][0]                       */
        movq    -112(%rbp), %r15         /* n*8                             */
        leaq    (%r10,%r15), %r11        /* &A[i0+1][0]                     */
        leaq    (%r11,%r15), %r13        /* &A[i0+2][0]                     */
        leaq    (%r13,%r15), %r14        /* &A[i0+3][0]                     */
        shlq    $2, %r15                 /* 4 rows -> 4*n*8                 */
        movq    -64(%rbp), %rbx          /* rows left                       */
        movq    16(%rbp), %rdi           /* w                               */
        movq    24(%rbp), %rsi           /* x                               */
        vmovsd  -48(%rbp), %xmm15        /* alpha                           */
        cmpq    $4, %rbx
        jb      .L4chk
.L4blk:
        xorq    %rcx, %rcx
        vxorpd  %xmm8,  %xmm8,  %xmm8
        vxorpd  %xmm9,  %xmm9,  %xmm9
        vxorpd  %xmm10, %xmm10, %xmm10
        vxorpd  %xmm11, %xmm11, %xmm11
.L4j:
        vmovsd  (%rsi,%rcx,8), %xmm12    /* x[j]                            */
        vmovsd  (%r10,%rcx,8), %xmm0
        vmovsd  (%r11,%rcx,8), %xmm1
        vmovsd  (%r13,%rcx,8), %xmm2
        vmovsd  (%r14,%rcx,8), %xmm3
        vmulsd  %xmm12, %xmm0, %xmm0
        vmulsd  %xmm12, %xmm1, %xmm1
        vmulsd  %xmm12, %xmm2, %xmm2
        vmulsd  %xmm12, %xmm3, %xmm3
        vaddsd  %xmm0,  %xmm8,  %xmm8
        vaddsd  %xmm1,  %xmm9,  %xmm9
        vaddsd  %xmm2,  %xmm10, %xmm10
        vaddsd  %xmm3,  %xmm11, %xmm11
        incq    %rcx
        cmpq    %rcx, %r12
        jne     .L4j
        vmulsd  %xmm15, %xmm8,  %xmm8
        vmulsd  %xmm15, %xmm9,  %xmm9
        vmulsd  %xmm15, %xmm10, %xmm10
        vmulsd  %xmm15, %xmm11, %xmm11
        vmovsd  (%rdi), %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        vmovsd  8(%rdi), %xmm0
        vaddsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi)
        vmovsd  16(%rdi), %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, 16(%rdi)
        vmovsd  24(%rdi), %xmm0
        vaddsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 24(%rdi)
        addq    $32, %rdi
        addq    %r15, %r10
        addq    %r15, %r11
        addq    %r15, %r13
        addq    %r15, %r14
        subq    $4, %rbx
        cmpq    $4, %rbx
        jae     .L4blk
.L4chk:
        testq   %rbx, %rbx
        jz      .Ldone
.L4one:
        xorq    %rcx, %rcx
        vxorpd  %xmm8, %xmm8, %xmm8
.L4oj:
        vmovsd  (%r10,%rcx,8), %xmm0
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm8, %xmm8
        incq    %rcx
        cmpq    %rcx, %r12
        jne     .L4oj
        vmulsd  %xmm15, %xmm8, %xmm8
        vmovsd  (%rdi), %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    -112(%rbp), %r10         /* next row of A                   */
        decq    %rbx
        jnz     .L4one

.Ldone:
        vzeroupper
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
