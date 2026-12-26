/*
 * gemver  --  x86-64 implementation (System V AMD64 ABI, GNU as, AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * Registers:
 *   rdi = n            xmm0 = alpha       xmm1 = beta
 *   rsi = A            rdx = u1           rcx = v1
 *   r8  = u2           r9  = v2
 *   stack: w, x, y, z  at 8,16,24,32(%rsp) on entry
 *
 * After the 5 callee-saved pushes (rbx, r12..r15) they are at
 * 48,56,64,72(%rsp) and are kept in r10(w), r11(x), rbx(y), r12(z).
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* alpha and beta -> all four lanes of ymm0 / ymm1 */
        vbroadcastsd %xmm0, %ymm0
        vbroadcastsd %xmm1, %ymm1

        /* stack arguments */
        movq    48(%rsp), %r10              /* w */
        movq    56(%rsp), %r11              /* x */
        movq    64(%rsp), %rbx              /* y */
        movq    72(%rsp), %r12              /* z */

        movq    %rdi, %r15
        andq    $-4, %r15                   /* r15 = n & ~3 */

        /* ---------------------------------------------------------- */
        /* 1.  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]           */
        /* ---------------------------------------------------------- */
        movq    %rsi, %r13                  /* &A[i][0] */
        xorq    %r14, %r14                  /* i = 0 */
.Lrow_a:
        vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .Lsc_a
.Lvec_a:
        vmovupd (%r13,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm5    /* u1[i]*v1[j] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  (%r9,%rax,8), %ymm3, %ymm5     /* u2[i]*v2[j] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_a
.Lsc_a:
        cmpq    %rdi, %rax
        jae     .Lnxt_a
        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  (%r9,%rax,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lsc_a
.Lnxt_a:
        leaq    (%r13,%rdi,8), %r13         /* next row of A */
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_a

        /* ---------------------------------------------------------- */
        /* 2.  x[i] += beta * sum_j A[j][i] * y[j]                     */
        /*     (walk rows of A: x[c] += (beta*y[r]) * A[r][c])          */
        /* ---------------------------------------------------------- */
        movq    %rsi, %r13
        xorq    %r14, %r14                  /* row index r */
.Lrow_b:
        vbroadcastsd (%rbx,%r14,8), %ymm2   /* y[r] */
        vmulpd  %ymm1, %ymm2, %ymm2         /* t = beta*y[r] */

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .Lsc_b
.Lvec_b:
        vmovupd (%r11,%rax,8), %ymm4
        vmulpd  (%r13,%rax,8), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_b
.Lsc_b:
        cmpq    %rdi, %rax
        jae     .Lnxt_b
        vmovsd  (%r11,%rax,8), %xmm4
        vmulsd  (%r13,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .Lsc_b
.Lnxt_b:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_b

        /* ---------------------------------------------------------- */
        /* 3.  x[i] += z[i]                                            */
        /* ---------------------------------------------------------- */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .Lsc_z
.Lvec_z:
        vmovupd (%r11,%rax,8), %ymm2
        vaddpd  (%r12,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lvec_z
.Lsc_z:
        cmpq    %rdi, %rax
        jae     .Llast
        vmovsd  (%r11,%rax,8), %xmm2
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)
        incq    %rax
        jmp     .Lsc_z

        /* ---------------------------------------------------------- */
        /* 4.  w[i] += alpha * sum_j A[i][j]*x[j]                      */
        /* ---------------------------------------------------------- */
.Llast:
        movq    %rdi, %rdx
        andq    $-16, %rdx                  /* rdx = n & ~15  (u1 not needed any more) */
        movq    %rsi, %r13
        xorq    %r14, %r14                  /* i = 0 */
.Lrow_w:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

        xorq    %rax, %rax
        cmpq    %rdx, %rax
        jae     .Ldot4
.Ldot16:                                    /* 16 elements / iteration, 4 accumulators */
        vmovupd (%r13,%rax,8), %ymm6
        vmulpd  (%r11,%rax,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd 32(%r13,%rax,8), %ymm6
        vmulpd  32(%r11,%rax,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 64(%r13,%rax,8), %ymm6
        vmulpd  64(%r11,%rax,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd 96(%r13,%rax,8), %ymm6
        vmulpd  96(%r11,%rax,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    $16, %rax
        cmpq    %rdx, %rax
        jb      .Ldot16
.Ldot4:
        cmpq    %r15, %rax
        jae     .Ldotred
.Ldot4l:                                    /* 4 elements / iteration */
        vmovupd (%r13,%rax,8), %ymm6
        vmulpd  (%r11,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Ldot4l
.Ldotred:                                   /* reduce the 4 lanes to one scalar */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm6         /* d = sum of the vector part */
.Ldots:
        cmpq    %rdi, %rax
        jae     .Ldotdone
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        incq    %rax
        jmp     .Ldots
.Ldotdone:
        vmulsd  %xmm0, %xmm6, %xmm6         /* alpha * d */
        vaddsd  (%r10,%r14,8), %xmm6, %xmm6 /* w[i] + alpha*d */
        vmovsd  %xmm6, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow_w

        /* ------------------------- epilogue ------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section        .note.GNU-stack,"",@progbits
