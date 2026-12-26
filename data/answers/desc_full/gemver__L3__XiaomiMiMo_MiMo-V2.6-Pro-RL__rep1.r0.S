/*
 * gemver  --  x86-64 (System V AMD64 ABI, GNU assembler, AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 *   1)  A(i,j) += u1(i)*v1(j) + u2(i)*v2(j)        (A is n x n, row major)
 *   2)  x(j)   += (beta * A^T * y)(j) + z(j)
 *   3)  w(i)   += (alpha * A * x)(i)
 *
 * Register allocation (kept stable over the whole function):
 *   rdi    = n
 *   rbx    = base address of A
 *   r12    = w      r13 = x      r14 = y      r15 = z
 *   rbp    = n & ~3 (length of the vectorised part of every row)
 *   r10    = 8*n    (bytes per row of A)
 *   (%rsp) = alpha  8(%rsp) = beta
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        /* rdi = n, xmm0 = alpha, xmm1 = beta,
           rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
           8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z */

        testq   %rdi, %rdi
        jle     .Lret0

        /* read the four stack arguments before anything is pushed */
        movq    8(%rsp), %r12                /* w */
        movq    16(%rsp), %r13               /* x */
        movq    24(%rsp), %r14               /* y */
        movq    32(%rsp), %r15               /* z */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp
        vmovsd  %xmm0, (%rsp)                /* alpha */
        vmovsd  %xmm1, 8(%rsp)               /* beta  */

        movq    %rsi, %rbx                   /* rbx = A */
        movq    %rdi, %r10
        salq    $3, %r10                     /* r10 = 8*n */
        movq    %rdi, %rbp
        andq    $-4, %rbp                    /* rbp = n & ~3 */

/* ---------------------------------------------------------------------
 * Phase 1:  A(i,j) += u1(i)*v1(j) + u2(i)*v2(j)
 * --------------------------------------------------------------------- */
        movq    %rdi, %r11                   /* rows left */
.L1row:
        vbroadcastsd (%rdx), %ymm12          /* u1(i) */
        vbroadcastsd (%r8),  %ymm13          /* u2(i) */
        xorl    %eax, %eax                   /* j = 0 */
        testq   %rbp, %rbp
        jz      .L1s

        .p2align 4
.L1v:
        vmovupd (%rsi,%rax,8), %ymm14        /* A(i,j..j+3) */
        vmulpd  (%rcx,%rax,8), %ymm12, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        vmulpd  (%r9,%rax,8), %ymm13, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        vmovupd %ymm14, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .L1v
.L1s:
        cmpq    %rdi, %rax
        jae     .L1next
        vmovsd  (%rsi,%rax,8), %xmm14
        vmulsd  (%rcx,%rax,8), %xmm12, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  (%r9,%rax,8), %xmm13, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, (%rsi,%rax,8)
        incq    %rax
        jmp     .L1s
.L1next:
        addq    %r10, %rsi                   /* next row of A */
        addq    $8, %rdx                     /* u1++ */
        addq    $8, %r8                      /* u2++ */
        decq    %r11
        jnz     .L1row

/* ---------------------------------------------------------------------
 * Phase 2:  x(j) += beta * sum_i A(i,j)*y(i) + z(j)
 * --------------------------------------------------------------------- */
        movq    %rbx, %rsi                   /* A row pointer */
        movq    %r14, %rdx                   /* y row pointer */
        vbroadcastsd 8(%rsp), %ymm9          /* beta */
        movq    %rdi, %r11
.L2row:
        vbroadcastsd (%rdx), %ymm10          /* y(i) */
        xorl    %eax, %eax
        testq   %rbp, %rbp
        jz      .L2s

        .p2align 4
.L2v:
        vmovupd (%rsi,%rax,8), %ymm11
        vmulpd  %ymm9, %ymm11, %ymm11        /* beta * A(i,j) */
        vmulpd  %ymm10, %ymm11, %ymm11       /*      * y(i)    */
        vmovupd (%r13,%rax,8), %ymm12        /* x(j) */
        vaddpd  %ymm11, %ymm12, %ymm12
        vmovupd %ymm12, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .L2v
.L2s:
        cmpq    %rdi, %rax
        jae     .L2next
        vmovsd  (%rsi,%rax,8), %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11
        vmulsd  %xmm10, %xmm11, %xmm11
        vmovsd  (%r13,%rax,8), %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, (%r13,%rax,8)
        incq    %rax
        jmp     .L2s
.L2next:
        addq    %r10, %rsi
        addq    $8, %rdx                     /* y++ */
        decq    %r11
        jnz     .L2row

        /* x(j) += z(j) */
        xorl    %eax, %eax
        testq   %rbp, %rbp
        jz      .L2zs
        .p2align 4
.L2zv:
        vmovupd (%r13,%rax,8), %ymm11
        vmovupd (%r15,%rax,8), %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vmovupd %ymm11, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .L2zv
.L2zs:
        cmpq    %rdi, %rax
        jae     .L2zdone
        vmovsd  (%r13,%rax,8), %xmm11
        vmovsd  (%r15,%rax,8), %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmovsd  %xmm11, (%r13,%rax,8)
        incq    %rax
        jmp     .L2zs
.L2zdone:

/* ---------------------------------------------------------------------
 * Phase 3:  w(i) += alpha * sum_j A(i,j)*x(j)
 * --------------------------------------------------------------------- */
        vbroadcastsd (%rsp), %ymm8           /* alpha */
        movq    %rbx, %rsi                   /* A row pointer */
        movq    %r12, %rdx                   /* w row pointer */
        movq    %rdi, %r11
.L3row:
        vxorpd  %ymm13, %ymm13, %ymm13       /* accumulator */
        xorl    %eax, %eax
        testq   %rbp, %rbp
        jz      .L3s

        .p2align 4
.L3v:
        vmovupd (%rsi,%rax,8), %ymm11
        vmulpd  %ymm8, %ymm11, %ymm11        /* alpha * A(i,j) */
        vmovupd (%r13,%rax,8), %ymm12
        vmulpd  %ymm12, %ymm11, %ymm11       /*        * x(j)  */
        vaddpd  %ymm11, %ymm13, %ymm13
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .L3v
.L3s:
        cmpq    %rdi, %rax
        jae     .L3reduce
        vmovsd  (%rsi,%rax,8), %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11
        vmovsd  (%r13,%rax,8), %xmm12
        vmulsd  %xmm12, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13
        incq    %rax
        jmp     .L3s
.L3reduce:
        /* horizontal sum of the four lanes of ymm13 */
        vextractf128 $1, %ymm13, %xmm14
        vaddpd  %xmm13, %xmm14, %xmm14       /* [a0+a2, a1+a3] */
        vunpckhpd %xmm14, %xmm14, %xmm15     /* [a1+a3, a1+a3] */
        vaddsd  %xmm14, %xmm15, %xmm14       /* total          */
        vaddsd  (%rdx), %xmm14, %xmm14       /* w(i) + total   */
        vmovsd  %xmm14, (%rdx)
        addq    %r10, %rsi
        addq    $8, %rdx
        decq    %r11
        jnz     .L3row

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.Lret0:
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
