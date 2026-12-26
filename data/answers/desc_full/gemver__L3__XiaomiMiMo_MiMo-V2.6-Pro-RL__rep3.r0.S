        .text
        .globl  gemver
        .type   gemver, @function

/* void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * SysV arg regs:  rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1,
 *                 rcx=v1, r8=u2, r9=v2,
 *                 stack(+8..32 at entry): w, x, y, z
 *
 * Semantics (A is row-major n x n):
 *   1) A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x        += beta * (A^T * y)
 *      x        += z
 *   3) w        += alpha * (A * x)          (uses the updated A and x)
 */
gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* keeps rsp 16-byte aligned */

        vmovsd  %xmm0, 8(%rsp)          /* alpha */
        vmovsd  %xmm1, 16(%rsp)         /* beta  */
        movq    %rdi, %r15              /* n     */
        movq    %rsi, %r12              /* A     */
        leaq    0(,%r15,8), %rax        /* rax = rowBytes = 8*n */

        /* stack args now at: w=80(%rsp), x=88(%rsp), y=96(%rsp), z=104(%rsp) */

        /* ============================================================
           Phase 1:  A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
           ============================================================ */
        movq    %rdx, %rbx              /* u1 */
        movq    %rcx, %rbp              /* v1 */
        movq    %r8,  %r13              /* u2 */
        movq    %r9,  %rsi              /* v2 */

        movq    %r15, %r8
        andq    $-4, %r8                /* n4 = n & ~3 (elements)      */
        leaq    0(,%r8,8), %r8          /* byte end of the 4-wide part */

        xorq    %r14, %r14              /* i = 0 */
        movq    %r12, %rdi              /* &A[i][0] */

.L1_outer:
        vbroadcastsd (%rbx,%r14,8), %ymm6      /* s1 = u1[i] */
        vbroadcastsd (%r13,%r14,8), %ymm7      /* s2 = u2[i] */
        xorq    %rcx, %rcx
        testq   %r8, %r8
        je      .L1_tail
.L1_vec:
        vmovupd (%rbp,%rcx,1), %ymm0           /* v1[j..] */
        vmovupd (%rsi,%rcx,1), %ymm1           /* v2[j..] */
        vmulpd  %ymm6, %ymm0, %ymm0            /* s1*v1[j..] */
        vmulpd  %ymm7, %ymm1, %ymm1            /* s2*v2[j..] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rdi,%rcx,1), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rcx,1)
        addq    $32, %rcx
        cmpq    %r8, %rcx
        jb      .L1_vec
.L1_tail:
        cmpq    %rax, %rcx
        jae     .L1_next
        vmovsd  (%rbp,%rcx,1), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0            /* s1*v1[j] */
        vmovsd  (%rsi,%rcx,1), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1            /* s2*v2[j] */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdi,%rcx,1), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,1)
        addq    $8, %rcx
        jmp     .L1_tail
.L1_next:
        addq    %rax, %rdi                     /* next row of A */
        incq    %r14
        cmpq    %r15, %r14
        jb      .L1_outer

        /* ============================================================
           Phase 2:  x[j] += (beta * y[i]) * A[i*n+j] , all i
           (identical to x += beta*(A^T*y))
           ============================================================ */
        movq    88(%rsp), %rbx                 /* x */
        movq    96(%rsp), %rbp                 /* y */
        vbroadcastsd 16(%rsp), %ymm10          /* beta in 4 lanes */

        movq    %r15, %r8
        andq    $-4, %r8
        leaq    0(,%r8,8), %r8

        xorq    %r14, %r14
        movq    %r12, %rdi                     /* &A[i][0] */
.L2_outer:
        vbroadcastsd (%rbp,%r14,8), %ymm5      /* y[i] */
        vmulpd  %ymm10, %ymm5, %ymm5           /* t = beta*y[i], in all lanes */
        xorq    %rcx, %rcx
        testq   %r8, %r8
        je      .L2_tail
.L2_vec:
        vmovupd (%rdi,%rcx,1), %ymm0           /* A[i][j..] */
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (%rbx,%rcx,1), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rbx,%rcx,1)
        addq    $32, %rcx
        cmpq    %r8, %rcx
        jb      .L2_vec
.L2_tail:
        cmpq    %rax, %rcx
        jae     .L2_next
        vmovsd  (%rdi,%rcx,1), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  (%rbx,%rcx,1), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbx,%rcx,1)
        addq    $8, %rcx
        jmp     .L2_tail
.L2_next:
        addq    %rax, %rdi
        incq    %r14
        cmpq    %r15, %r14
        jb      .L2_outer

        /* ============================================================
           Phase 3:  x[i] += z[i]
           ============================================================ */
        movq    104(%rsp), %rsi                 /* z */
        movq    %r15, %r8
        andq    $-4, %r8
        leaq    0(,%r8,8), %r8
        xorq    %rcx, %rcx
        testq   %r8, %r8
        je      .L3_tail
.L3_vec:
        vmovupd (%rbx,%rcx,1), %ymm0
        vmovupd (%rsi,%rcx,1), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%rcx,1)
        addq    $32, %rcx
        cmpq    %r8, %rcx
        jb      .L3_vec
.L3_tail:
        cmpq    %rax, %rcx
        jae     .L4_start
        vmovsd  (%rbx,%rcx,1), %xmm0
        vmovsd  (%rsi,%rcx,1), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rcx,1)
        addq    $8, %rcx
        jmp     .L3_tail

        /* ============================================================
           Phase 4:  w[i] += alpha * sum_j( A[i*n+j] * x[j] )
           ============================================================ */
.L4_start:
        movq    80(%rsp), %r13                  /* w */
        movq    %r15, %r8
        andq    $-8, %r8                        /* n8 = n & ~7 (elements) */
        leaq    0(,%r8,8), %r8                  /* byte end of 8-wide part */

        xorq    %r14, %r14
        movq    %r12, %rdi
.L4_outer:
        vxorpd  %ymm1, %ymm1, %ymm1             /* acc lanes 0..3 */
        vxorpd  %ymm2, %ymm2, %ymm2             /* acc lanes 4..7 */
        vxorpd  %xmm4, %xmm4, %xmm4             /* scalar accumulator */
        xorq    %rcx, %rcx
        testq   %r8, %r8
        je      .L4_tail
.L4_vec:
        vmovupd (%rdi,%rcx,1), %ymm0            /* A[i][j..] */
        vmulpd  (%rbx,%rcx,1), %ymm0, %ymm0     /* * x[j..]   */
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 32(%rdi,%rcx,1), %ymm3
        vmulpd  32(%rbx,%rcx,1), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $64, %rcx
        cmpq    %r8, %rcx
        jb      .L4_vec
.L4_tail:
        cmpq    %rax, %rcx
        jae     .L4_sum
        vmovsd  (%rdi,%rcx,1), %xmm0
        vmulsd  (%rbx,%rcx,1), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        addq    $8, %rcx
        jmp     .L4_tail
.L4_sum:
        vaddpd  %ymm2, %ymm1, %ymm1             /* 8 partials */
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0             /* low lane = full sum */
        vaddsd  %xmm4, %xmm0, %xmm0             /* + scalar tail */
        vmulsd  8(%rsp), %xmm0, %xmm0           /* * alpha */
        vmovsd  (%r13,%r14,8), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%r14,8)
        addq    %rax, %rdi
        incq    %r14
        cmpq    %r15, %r14
        jb      .L4_outer

        /* ---- epilogue ---- */
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
