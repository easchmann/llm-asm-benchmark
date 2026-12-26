/*  gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
 *
 *  Register map (System V AMD64):
 *      rdi  = n                 xmm0 = alpha
 *      rsi  = A (base)          xmm1 = beta
 *      rdx  = u1
 *      rcx  = v1
 *      r8   = u2
 *      r9   = v2
 *      r10  = w                 r11  = x
 *      rbx  = y                 r12  = z
 *      r13  = pointer to the current row of A (advances by 8*n)
 *      r14  = row index
 *      rax  = column index
 *      r15  = n & ~3 (vector part length)
 *
 *  ymm2..ymm7 are temporaries; alpha/beta stay in xmm0/xmm1.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        /* save callee-saved registers (5 * 8 = 40 bytes) */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack args are now at 48, 56, 64, 72(%rsp) */
        movq    48(%rsp), %r10          /* w */
        movq    56(%rsp), %r11          /* x */
        movq    64(%rsp), %rbx          /* y */
        movq    72(%rsp), %r12          /* z */

        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & ~3 */


/* ------------------------------------------------------------------ */
/*  Step 1:  A = A + u1*v1' + u2*v2'                                   */
/* ------------------------------------------------------------------ */
        movq    %rsi, %r13              /* current row of A */
        xorq    %r14, %r14              /* i = 0 */
.L1_row:
        vmovsd          (%rdx,%r14,8), %xmm4    /* u1[i] */
        vbroadcastsd    %xmm4, %ymm4
        vmovsd          (%r8,%r14,8), %xmm5     /* u2[i] */
        vbroadcastsd    %xmm5, %ymm5

        xorq    %rax, %rax              /* j = 0 */
        cmpq    %r15, %rax
        jae     .L1_scalar
        .p2align 4
.L1_vec:
        vmovupd (%r13,%rax,8), %ymm3            /* A[i][j]          */
        vmulpd  (%rcx,%rax,8), %ymm4, %ymm2     /* u1[i]*v1[j]      */
        vaddpd  %ymm2, %ymm3, %ymm3             /* A + u1*v1        */
        vmulpd  (%r9,%rax,8), %ymm5, %ymm2      /* u2[i]*v2[j]      */
        vaddpd  %ymm2, %ymm3, %ymm3             /* + u2*v2          */
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L1_vec
.L1_scalar:
        cmpq    %rdi, %rax
        jae     .L1_rowdone
        .p2align 4
.L1_tail:
        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm4, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmulsd  (%r9,%rax,8), %xmm5, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .L1_tail
.L1_rowdone:
        leaq    (%r13,%rdi,8), %r13     /* next row of A */
        addq    $1, %r14
        cmpq    %rdi, %r14
        jb      .L1_row


/* ------------------------------------------------------------------ */
/*  Step 2:  x = x + beta * A^T * y   (use the fully updated A)        */
/* ------------------------------------------------------------------ */
        movq    %rsi, %r13
        xorq    %r14, %r14              /* r = 0 */
.L2_row:
        vmovsd          (%rbx,%r14,8), %xmm6    /* y[r]      */
        vmulsd          %xmm1, %xmm6, %xmm6     /* beta*y[r] */
        vbroadcastsd    %xmm6, %ymm6

        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L2_scalar
        .p2align 4
.L2_vec:
        vmovupd (%r11,%rax,8), %ymm3
        vmulpd  (%r13,%rax,8), %ymm6, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L2_vec
.L2_scalar:
        cmpq    %rdi, %rax
        jae     .L2_rowdone
        .p2align 4
.L2_tail:
        vmovsd  (%r11,%rax,8), %xmm3
        vmulsd  (%r13,%rax,8), %xmm6, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .L2_tail
.L2_rowdone:
        leaq    (%r13,%rdi,8), %r13
        addq    $1, %r14
        cmpq    %rdi, %r14
        jb      .L2_row


/* ------------------------------------------------------------------ */
/*  Step 3:  x = x + z                                                 */
/* ------------------------------------------------------------------ */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L3_scalar
        .p2align 4
.L3_vec:
        vmovupd (%r11,%rax,8), %ymm3
        vmovupd (%r12,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L3_vec
.L3_scalar:
        cmpq    %rdi, %rax
        jae     .L3_done
        .p2align 4
.L3_tail:
        vmovsd  (%r11,%rax,8), %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .L3_tail
.L3_done:


/* ------------------------------------------------------------------ */
/*  Step 4:  w = w + alpha * A * x   (uses the updated x)              */
/* ------------------------------------------------------------------ */
        movq    %rsi, %r13
        xorq    %r14, %r14              /* i = 0 */
.L4_row:
        vxorpd  %ymm3, %ymm3, %ymm3             /* dot accumulator */
        xorq    %rax, %rax
        cmpq    %r15, %rax
        jae     .L4_tail                        /* nothing to reduce */
        .p2align 4
.L4_vec:
        vmovupd (%r13,%rax,8), %ymm2            /* A[i][j] */
        vmulpd  (%r11,%rax,8), %ymm2, %ymm2     /* * x[j]  */
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .L4_vec
        /* horizontal reduction: xmm3[0] = sum of the 4 lanes */
        vextractf128 $1, %ymm3, %xmm2
        vaddpd  %xmm2, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
.L4_tail:
        cmpq    %rdi, %rax
        jae     .L4_dotdone
        .p2align 4
.L4_dot:
        vmovsd  (%r13,%rax,8), %xmm2
        vmulsd  (%r11,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .L4_dot
.L4_dotdone:
        vmulsd  %xmm0, %xmm3, %xmm3             /* alpha * dot */
        vaddsd  (%r10,%r14,8), %xmm3, %xmm3     /* + w[i]      */
        vmovsd  %xmm3, (%r10,%r14,8)
        leaq    (%r13,%rdi,8), %r13
        addq    $1, %r14
        cmpq    %rdi, %r14
        jb      .L4_row


/* ------------------------------------------------------------------ */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
