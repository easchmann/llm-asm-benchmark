/* gemver.S  --  x86-64 AVX / AVX2 implementation of gemver
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is n x n row-major.  The function computes, in this order
 *     A = A + u1 v1^T + u2 v2^T
 *     x = x + beta A^T y + z
 *     w = w + alpha A x
 *
 * System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
 * r8=u2, r9=v2, stack: w, x, y, z (at 8/16/24/32(%rsp) on entry).
 *
 * Register usage
 *   rdi   n                    rsi  A base
 *   r13   current row of A     r14  row index      rax  column index
 *   r15   n & -4               rdx  scratch (step 4)
 *   r10   w                    r11  x              rbx  y    r12  z
 *   xmm0  alpha (preserved)    xmm1 beta (preserved)
 *   ymm2..ymm7  temporaries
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
        /* five pushes: stack arguments are now at 48/56/64/72(%rsp) */
        movq    48(%rsp), %r10              /* w */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    72(%rsp), %r12              /* z */

        movq    %rdi, %r15
        andq    $-4, %r15                   /* n & -4 : end of 4-wide part */

        /* ---------------------------------------------------------- */
        /* 1)  A = A + u1 v1^T + u2 v2^T                               */
        /* ---------------------------------------------------------- */
        movq    %rsi, %r13                  /* row pointer in A */
        xorl    %r14d, %r14d                /* i = 0 */
.L1_row:
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
        vbroadcastsd (%r8,%r14,8),  %ymm3   /* u2[i] */
        xorl    %eax, %eax                  /* j = 0 */
        testq   %r15, %r15
        je      .L1_tail
        .p2align 4
.L1_vec:
        vmovupd (%rcx,%rax,8), %ymm4        /* v1[j..] */
        vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j..] */
        vmovupd (%r9,%rax,8),  %ymm5        /* v2[j..] */
        vmulpd  %ymm3, %ymm5, %ymm5         /* u2[i]*v2[j..] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L1_vec
.L1_tail:
        cmpq    %rdi, %rax
        jge     .L1_next
.L1_taill:
        vmovsd  (%rcx,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%rax,8),  %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L1_taill
.L1_next:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L1_row

        /* ---------------------------------------------------------- */
        /* 2)  x = x + beta A^T y   (A already updated)                */
        /*     for each row r:  x[c] += (beta*y[r]) * A[r][c]          */
        /* ---------------------------------------------------------- */
        movq    %rsi, %r13
        xorl    %r14d, %r14d
        vbroadcastsd %xmm1, %ymm7           /* beta */
.L2_row:
        vbroadcastsd (%rbx,%r14,8), %ymm2   /* y[r] */
        vmulpd  %ymm7, %ymm2, %ymm2         /* t = beta*y[r] */
        xorl    %eax, %eax
        testq   %r15, %r15
        je      .L2_tail
        .p2align 4
.L2_vec:
        vmovupd (%r13,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  (%r11,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L2_vec
.L2_tail:
        cmpq    %rdi, %rax
        jge     .L2_next
.L2_taill:
        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r11,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L2_taill
.L2_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L2_row

        /* ---------------------------------------------------------- */
        /* 3)  x = x + z                                               */
        /* ---------------------------------------------------------- */
        xorl    %eax, %eax
        testq   %r15, %r15
        je      .L3_tail
        .p2align 4
.L3_vec:
        vmovupd (%r12,%rax,8), %ymm2
        vaddpd  (%r11,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L3_vec
.L3_tail:
        cmpq    %rdi, %rax
        jge     .L4_start
.L3_taill:
        vmovsd  (%r12,%rax,8), %xmm2
        vaddsd  (%r11,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L3_taill

        /* ---------------------------------------------------------- */
        /* 4)  w = w + alpha A x   (x already updated)                 */
        /*     for each row i:  d = dot(A[i], x);  w[i] += alpha*d     */
        /* ---------------------------------------------------------- */
.L4_start:
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.L4_row:
        vxorpd  %ymm4, %ymm4, %ymm4         /* accumulator 0 */
        vxorpd  %ymm5, %ymm5, %ymm5         /* accumulator 1 */
        movq    %r15, %rdx
        andq    $-8, %rdx                   /* n & -8 : 8-wide part */
        xorl    %eax, %eax
        testq   %rdx, %rdx
        je      .L4_vec4
        .p2align 4
.L4_vec8:
        vmovupd (%r13,%rax,8), %ymm2
        vmovupd (%r11,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd 32(%r13,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $8, %rax
        cmpq    %rdx, %rax
        jb      .L4_vec8
.L4_vec4:
        cmpq    %r15, %rax                  /* msb(set) element left? */
        jae     .L4_reduce
        vmovupd (%r13,%rax,8), %ymm2
        vmovupd (%r11,%rax,8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        addq    $4, %rax
.L4_reduce:
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm3         /* xmm3[0] = sum */
        /* scalar tail: alpha*x[j] for the remaining n & 3 elements */
        cmpq    %rdi, %rax
        jge     .L4_fin
.L4_taill:
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L4_taill
.L4_fin:
        vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L4_row

        /* done */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
