/*
 * void gesummv(long n,
 *              double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp,
 *              const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B
 *   rcx = tmp   (scratch only; contents are not required)
 *   r8  = x, r9 = y
 *
 * A and B are row-major n x n matrices; tmp, x, y have n elements.
 *
 * Implementation: for every row i, tmp[i] is the dot product (A row) . x
 * and y[i] the dot product (B row) . x; both are accumulated in a single
 * pass over the row (8 columns of A, B and x per iteration, AVX 256-bit),
 * the remaining columns are handled one by one.  The row result is
 *   y[i] = alpha * tmp[i] + beta * y[i]
 * tmp[i] need not be stored.
 *
 * Only AVX-class instructions are used (superset of SSE2), no calls,
 * no callee-saved registers touched.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vmovapd %xmm0, %xmm12                /* alpha */
        vmovapd %xmm1, %xmm13                /* beta  */

        leaq    (,%rdi,8), %r11              /* r11 = 8*n : byte length of a row */
        movq    %rdi, %r10
        andq    $-8, %r10                    /* n & ~7 columns in the main loop */
        leaq    (,%r10,8), %r10              /* r10 = 8*(n&~7): byte length of it
                                                (also the offset where the tail starts) */

        movq    %rdi, %rcx                   /* rows remaining */

        .p2align 4
.Lrow:
        /* vector accumulators: ymm0/ymm1 -> tmp[i], ymm2/ymm3 -> y[i] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        /* scalar accumulators for the columns that do not fill a vector */
        vxorpd  %xmm14, %xmm14, %xmm14
        vxorpd  %xmm15, %xmm15, %xmm15

        xorl    %eax, %eax                   /* j*8 : byte offset inside the row */
        testq   %r10, %r10
        jz      .Lvecdone

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rax),   %ymm4         /* A[i][j .. j+3]   */
        vmovupd 32(%rsi,%rax), %ymm5         /* A[i][j+4 .. j+7] */
        vmovupd (%rdx,%rax),   %ymm6         /* B[i][j .. j+3]   */
        vmovupd 32(%rdx,%rax), %ymm7         /* B[i][j+4 .. j+7] */
        vmovupd (%r8,%rax),    %ymm8         /* x[j .. j+3]      */
        vmovupd 32(%r8,%rax),  %ymm9         /* x[j+4 .. j+7]    */

        vmulpd  %ymm8, %ymm4, %ymm4          /* A * x  */
        vmulpd  %ymm9, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm6, %ymm6          /* B * x  */
        vmulpd  %ymm9, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $64, %rax
        cmpq    %r10, %rax
        jb      .Lvec
.Lvecdone:

        /* scalar tail: the last (n & 7) columns of the row */
        cmpq    %r11, %rax
        jae     .Lsum

        .p2align 4
.Ltail:
        vmovsd  (%rsi,%rax), %xmm4           /* A[i][j] */
        vmovsd  (%r8,%rax),  %xmm5           /* x[j]    */
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm14, %xmm14
        vmovsd  (%rdx,%rax), %xmm6           /* B[i][j] */
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm15, %xmm15
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lsum:
        /* horizontal sum of the A accumulators: tmp[i] */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd      %xmm0, %xmm4, %xmm4
        vhaddpd     %xmm4, %xmm4, %xmm4      /* all lanes = total sum */
        vaddsd      %xmm14, %xmm4, %xmm4     /* + scalar tail */

        /* horizontal sum of the B accumulators: y[i] */
        vaddpd      %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm5
        vaddpd      %xmm2, %xmm5, %xmm5
        vhaddpd     %xmm5, %xmm5, %xmm5
        vaddsd      %xmm15, %xmm5, %xmm5     /* + scalar tail */

        /* y[i] = alpha * tmp[i] + beta * y[i] */
        vmulsd      %xmm4, %xmm12, %xmm4
        vmulsd      %xmm5, %xmm13, %xmm5
        vaddsd      %xmm5, %xmm4, %xmm4
        vmovsd      %xmm4, (%r9)

        /* next row */
        addq        $8, %r9
        addq        %r11, %rsi
        addq        %r11, %rdx
        decq        %rcx
        jnz         .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
