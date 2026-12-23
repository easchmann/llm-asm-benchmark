/* gemver.S
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V AMD64:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 *   w, x, y, z passed on the stack (8/16/24/32 above rsp at entry).
 *
 * After pushing 5 callee-saved registers (40 bytes) they sit at
 * 48/56/64/72(%rsp).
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

        movq    48(%rsp), %r10          /* w  */
        movq    56(%rsp), %r11          /* x  */
        movq    64(%rsp), %rbx          /* y  */
        movq    72(%rsp), %r12          /* z  */

        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & ~3: vector column bound */

        /* -----------------------------------------------------------
         * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
         * --------------------------------------------------------- */
        movq    %rsi, %r13              /* r13 = &A[i][0] */
        xorl    %r14d, %r14d            /* i = 0 */
.L1_row:
        cmpq    %rdi, %r14
        jae     .L1_done
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] x4 */
        vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] x4 */
        xorl    %eax, %eax                  /* j = 0 */
.L1_vec:
        cmpq    %r15, %rax
        jae     .L1_tail
        vmovupd (%rcx,%rax,8), %ymm4        /* v1[j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1[j] */
        vmovupd (%r13,%rax,8), %ymm5        /* A[i][j..j+3] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd (%r9,%rax,8), %ymm4         /* v2[j..j+3] */
        vmulpd  %ymm3, %ymm4, %ymm4         /* u2[i]*v2[j] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1_vec
.L1_tail:
        cmpq    %rdi, %rax
        jae     .L1_next
        /* xmm2 = u1[i], xmm3 = u2[i] (low lanes of the broadcasts) */
        vmovsd  (%rcx,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4         /* u1[i]*v1[j] */
        vmovsd  (%r9,%rax,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5         /* u2[i]*v2[j] */
        vmovsd  (%r13,%rax,8), %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        addq    $1, %rax
        jmp     .L1_tail
.L1_next:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        addq    $1, %r14
        jmp     .L1_row
.L1_done:

        /* -----------------------------------------------------------
         * Step 2: x += beta * A^T * y   (uses updated A)
         *   row r:  t = beta*y[r];  x[c] += t * A[r][c]
         * --------------------------------------------------------- */
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.L2_row:
        cmpq    %rdi, %r14
        jae     .L2_done
        vmovsd  (%rbx,%r14,8), %xmm2        /* y[r] */
        vmulsd  %xmm1, %xmm2, %xmm2         /* t = beta*y[r] */
        vpermilpd $0, %xmm2, %xmm2          /* [t, t] */
        vinsertf128 $1, %xmm2, %ymm2, %ymm2 /* [t, t, t, t] */
        xorl    %eax, %eax
.L2_vec:
        cmpq    %r15, %rax
        jae     .L2_tail
        vmovupd (%r13,%rax,8), %ymm4        /* A[r][c..c+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r11,%rax,8), %ymm5        /* x[c..c+3] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L2_vec
.L2_tail:
        cmpq    %rdi, %rax
        jae     .L2_next
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4         /* t * A[r][c] */
        vmovsd  (%r11,%rax,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L2_tail
.L2_next:
        leaq    (%r13,%rdi,8), %r13
        addq    $1, %r14
        jmp     .L2_row
.L2_done:

        /* -----------------------------------------------------------
         * Step 3: x += z
         * --------------------------------------------------------- */
        xorl    %eax, %eax
.L3_vec:
        cmpq    %r15, %rax
        jae     .L3_tail
        vmovupd (%r11,%rax,8), %ymm4
        vaddpd  (%r12,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L3_vec
.L3_tail:
        cmpq    %rdi, %rax
        jae     .L3_done
        vmovsd  (%r11,%rax,8), %xmm4
        vaddsd  (%r12,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        addq    $1, %rax
        jmp     .L3_tail
.L3_done:

        /* -----------------------------------------------------------
         * Step 4: w[i] += alpha * dot(A[i][:], x)   (final A and x)
         * --------------------------------------------------------- */
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.L4_row:
        cmpq    %rdi, %r14
        jae     .L4_done
        vxorpd  %ymm3, %ymm3, %ymm3         /* 4-lane accumulator */
        xorl    %eax, %eax
.L4_vec:
        cmpq    %r15, %rax
        jae     .L4_reduce
        vmovupd (%r13,%rax,8), %ymm4        /* A[i][j..j+3] */
        vmulpd  (%r11,%rax,8), %ymm4, %ymm4 /* * x[j..j+3] */
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %rax
        jmp     .L4_vec
.L4_reduce:                                 /* horizontal sum -> xmm3[0] */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3
.L4_tail:
        cmpq    %rdi, %rax
        jae     .L4_store
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%r11,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $1, %rax
        jmp     .L4_tail
.L4_store:
        vmulsd  %xmm0, %xmm3, %xmm3         /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm3, %xmm3 /* + w[i] */
        vmovsd  %xmm3, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13
        addq    $1, %r14
        jmp     .L4_row
.L4_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
