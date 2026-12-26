/* gemver.s -- x86-64 AVX/AVX2 implementation of the GEMVER kernel
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 *   A += u1*v1' + u2*v2'
 *   x += beta*A'*y + z
 *   w += alpha*A*x
 *
 * System V AMD64 parameter registers:
 *   rdi = n        xmm0 = alpha
 *   rsi = A        xmm1 = beta
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2       8(%rsp)  = w     16(%rsp) = x
 *   r9  = v2       24(%rsp) = y     32(%rsp) = z
 *
 * Callee-saved registers used inside: r12 = w, r13 = x, r14 = y, r15 = z,
 * r10 = 8*n (row stride in bytes).  xmm0/xmm1 (alpha, beta) are never
 * overwritten; all code is VEX encoded.
 */

        .section .note.GNU-stack,"",@progbits

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* the four pointer arguments are now at 56/64/72/80(%rsp) */
        movq    56(%rsp), %r12          /* w */
        movq    64(%rsp), %r13          /* x */
        movq    72(%rsp), %r14          /* y */
        movq    80(%rsp), %r15          /* z */

        testq   %rdi, %rdi
        jle     .Lret

        leaq    (,%rdi,8), %r10         /* bytes in one row of A */

        /* ==================================================================
           1)  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
           ================================================================== */
        movq    %r10, %rax
        andq    $-32, %rax              /* end of the 4-wide run (bytes) */
        movq    %rsi, %rbp              /* row pointer: &A[i][0] */
        xorq    %rbx, %rbx              /* i = 0 */

.L1row:
        vbroadcastsd (%rdx,%rbx,8), %ymm2       /* u1[i] */
        vbroadcastsd (%r8,%rbx,8), %ymm3        /* u2[i] */

        xorq    %r11, %r11                      /* byte offset inside row */
.L1vec:
        cmpq    %rax, %r11
        jae     .L1rem
        vmovupd (%rbp,%r11), %ymm4              /* A[i][j..j+3]  */
        vmovupd (%rcx,%r11), %ymm5              /* v1[j..j+3]    */
        vmovupd (%r9,%r11), %ymm6               /* v2[j..j+3]    */
        vmulpd  %ymm2, %ymm5, %ymm5             /* u1[i]*v1[j]   */
        vmulpd  %ymm3, %ymm6, %ymm6             /* u2[i]*v2[j]   */
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rbp,%r11)
        addq    $32, %r11
        jmp     .L1vec

.L1rem:
        cmpq    %r10, %r11
        jae     .L1next
        vmovsd  (%rbp,%r11), %xmm4
        vmovsd  (%rcx,%r11), %xmm5
        vmovsd  (%r9,%r11), %xmm6
        vmulsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rbp,%r11)
        addq    $8, %r11
        jmp     .L1rem

.L1next:
        addq    %r10, %rbp              /* next row of A */
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L1row

        /* ==================================================================
           2)  x[j] += beta * sum_i A[i][j]*y[i] + z[j]
           Accumulated column-wise in vector registers, so A is streamed
           row-wise and x,z are only touched once per column block.
           ================================================================== */
        movq    %r10, %rax
        andq    $-64, %rax              /* end of the 8-column runs */
        xorq    %r11, %r11              /* byte offset of the column block */

        /* ---- blocks of 8 columns, two independent accumulators ---- */
.L2b8:
        cmpq    %rax, %r11
        jae     .L2b4chk
        leaq    (%rsi,%r11), %rbp               /* &A[0][j] */
        vxorpd  %ymm2, %ymm2, %ymm2            /* acc0 */
        vxorpd  %ymm3, %ymm3, %ymm3            /* acc1 */
        xorq    %rbx, %rbx                      /* i = 0 */
.L2i8:
        cmpq    %rdi, %rbx
        jae     .L2f8
        vbroadcastsd (%r14,%rbx,8), %ymm4       /* y[i] */
        vmovupd (%rbp), %ymm5                   /* A[i][j..j+3]   */
        vmovupd 32(%rbp), %ymm6                 /* A[i][j+4..j+7] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    %r10, %rbp                      /* next row */
        incq    %rbx
        jmp     .L2i8
.L2f8:
        vbroadcastsd %xmm1, %ymm4               /* beta */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vmovupd (%r13,%r11), %ymm4              /* x[j..j+3]   */
        vmovupd 32(%r13,%r11), %ymm5            /* x[j+4..j+7] */
        vmovupd (%r15,%r11), %ymm6              /* z[j..j+3]   */
        vmovupd 32(%r15,%r11), %ymm7            /* z[j+4..j+7] */
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5
        vmovupd %ymm4, (%r13,%r11)
        vmovupd %ymm5, 32(%r13,%r11)
        addq    $64, %r11
        jmp     .L2b8

        /* ---- at most one block of 4 columns ---- */
.L2b4chk:
        movq    %r10, %rdx
        subq    %r11, %rdx
        cmpq    $32, %rdx
        jb      .L2sc
        leaq    (%rsi,%r11), %rbp
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rbx, %rbx
.L2i4:
        cmpq    %rdi, %rbx
        jae     .L2f4
        vbroadcastsd (%r14,%rbx,8), %ymm3
        vmovupd (%rbp), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    %r10, %rbp
        incq    %rbx
        jmp     .L2i4
.L2f4:
        vbroadcastsd %xmm1, %ymm3               /* beta */
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd (%r13,%r11), %ymm4
        vmovupd (%r15,%r11), %ymm5
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%r11)
        addq    $32, %r11

        /* ---- remaining 0..3 columns, scalar over the rows ---- */
.L2sc:
        cmpq    %r10, %r11
        jae     .L2done
        leaq    (%rsi,%r11), %rbp
        xorq    %rbx, %rbx
        vxorpd  %xmm2, %xmm2, %xmm2
.L2is:
        cmpq    %rdi, %rbx
        jae     .L2fs
        vmovsd  (%rbp), %xmm3
        vmulsd  (%r14,%rbx,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    %r10, %rbp
        incq    %rbx
        jmp     .L2is
.L2fs:
        vmulsd  %xmm1, %xmm2, %xmm2             /* * beta */
        vaddsd  (%r13,%r11), %xmm2, %xmm2
        vaddsd  (%r15,%r11), %xmm2, %xmm2       /* + z[j] */
        vmovsd  %xmm2, (%r13,%r11)
        addq    $8, %r11
        jmp     .L2sc

.L2done:

        /* ==================================================================
           3)  w[i] += alpha * sum_j A[i][j]*x[j]
           ================================================================== */
        movq    %r10, %rax
        andq    $-64, %rax                      /* end of the 8-wide runs */
        movq    %rsi, %rbp                      /* row pointer */
        xorq    %rbx, %rbx                      /* i = 0 */

.L3row:
        vxorpd  %ymm2, %ymm2, %ymm2            /* acc0 */
        vxorpd  %ymm3, %ymm3, %ymm3            /* acc1 */
        xorq    %r11, %r11
.L3v8:
        cmpq    %rax, %r11
        jae     .L3v4chk
        vmovupd (%rbp,%r11), %ymm4
        vmovupd 32(%rbp,%r11), %ymm5
        vmovupd (%r13,%r11), %ymm6
        vmovupd 32(%r13,%r11), %ymm7
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $64, %r11
        jmp     .L3v8

        /* ---- one 4-wide chunk at most ---- */
.L3v4chk:
        movq    %r10, %rdx
        subq    %r11, %rdx
        cmpq    $32, %rdx
        jb      .L3sc
        vmovupd (%rbp,%r11), %ymm4
        vmovupd (%r13,%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %r11

        /* ---- 0..3 leftover elements, scalar ---- */
.L3sc:
        vxorpd  %ymm5, %ymm5, %ymm5            /* tail sum */
.L3is:
        cmpq    %r10, %r11
        jae     .L3red
        vmovsd  (%rbp,%r11), %xmm4
        vmovsd  (%r13,%r11), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $8, %r11
        jmp     .L3is

        /* ---- horizontal reduction and w[i] update ---- */
.L3red:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2             /* [s0, s1] */
        vpermilpd $1, %xmm2, %xmm4              /* swapped  */
        vaddsd  %xmm4, %xmm2, %xmm2             /* total sum */
        vaddsd  %xmm5, %xmm2, %xmm2             /* + tail */
        vmulsd  %xmm0, %xmm2, %xmm2             /* * alpha */
        vaddsd  %xmm2, (%r12,%rbx,8), %xmm4
        vmovsd  %xmm4, (%r12,%rbx,8)

        addq    %r10, %rbp
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L3row

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
