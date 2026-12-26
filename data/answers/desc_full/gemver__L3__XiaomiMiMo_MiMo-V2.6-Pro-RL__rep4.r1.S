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
 * System V AMD64 argument registers:
 *   rdi = n        xmm0 = alpha
 *   rsi = A        xmm1 = beta
 *   rdx = u1       8(%rsp)  = w
 *   rcx = v1      16(%rsp)  = x
 *   r8  = u2      24(%rsp)  = y
 *   r9  = v2      32(%rsp)  = z
 *
 * Notes:
 *   - alpha and beta stay in %xmm0 / %xmm1 for the whole call; nothing
 *     writes to xmm0/xmm1/ymm0/ymm1.
 *   - scalar arithmetic uses register-only operand forms.  Memory is
 *     only used with vmovsd / vmovupd / vbroadcastsd.  (With three-operand
 *     VEX scalar ops the memory operand must be the *first* operand in
 *     AT&T syntax; a memory operand in the middle makes old GAS fail with
 *     "operand size mismatch for `vaddsd'".)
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

        /* stack args, shifted down by the six pushes */
        movq    56(%rsp), %r12          /* w */
        movq    64(%rsp), %r13          /* x */
        movq    72(%rsp), %r14          /* y */
        movq    80(%rsp), %r15          /* z */

        testq   %rdi, %rdi
        jle     .Ldone

        leaq    (,%rdi,8), %r10         /* bytes in one row of A */

        /* ==================================================================
           pass 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
           ================================================================== */
        movq    %r10, %rax
        andq    $-32, %rax              /* end of the 4-column runs */
        movq    %rsi, %rbp              /* &A[i][0] */
        xorq    %rbx, %rbx              /* i = 0 */

.L1row:
        vbroadcastsd (%rdx,%rbx,8), %ymm2       /* u1[i] */
        vbroadcastsd (%r8,%rbx,8), %ymm3        /* u2[i] */
        xorq    %r11, %r11

.L1vec:
        cmpq    %rax, %r11
        jae     .L1tail
        vmovupd (%rcx,%r11), %ymm4              /* v1[j..j+3] */
        vmovupd (%r9,%r11), %ymm5               /* v2[j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4             /* u1[i]*v1[j] */
        vmulpd  %ymm3, %ymm5, %ymm5             /* u2[i]*v2[j] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd (%rbp,%r11), %ymm6              /* A[i][j..j+3] */
        vaddpd  %ymm4, %ymm6, %ymm6
        vmovupd %ymm6, (%rbp,%r11)
        addq    $32, %r11
        jmp     .L1vec

.L1tail:
        cmpq    %r10, %r11
        jae     .L1next
        vmovsd  (%rcx,%r11), %xmm4
        vmovsd  (%r9,%r11), %xmm5
        vmulsd  %xmm2, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%rbp,%r11), %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%rbp,%r11)
        addq    $8, %r11
        jmp     .L1tail

.L1next:
        addq    %r10, %rbp
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L1row

        /* ==================================================================
           pass 2:  x[j] += beta * sum_i A[i][j]*y[i] + z[j]
           Accumulated per block of 4 columns in ymm registers; A is
           streamed row-wise, x and z are touched once per block.
           ================================================================== */
        movq    %r10, %rax
        andq    $-32, %rax
        xorq    %r11, %r11

.L2col:
        cmpq    %rax, %r11
        jae     .L2tail
        leaq    (%rsi,%r11), %rbp               /* &A[0][j] */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rbx, %rbx                      /* i = 0 */
.L2row:
        cmpq    %rdi, %rbx
        jae     .L2fin
        vbroadcastsd (%r14,%rbx,8), %ymm3       /* y[i] */
        vmovupd (%rbp), %ymm4                   /* A[i][j..j+3] */
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    %r10, %rbp
        incq    %rbx
        jmp     .L2row
.L2fin:
        vbroadcastsd %xmm1, %ymm3               /* beta */
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd (%r13,%r11), %ymm3              /* x[j..j+3] */
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd (%r15,%r11), %ymm4              /* z[j..j+3] */
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%r11)
        addq    $32, %r11
        jmp     .L2col

        /* remaining 0..3 columns, scalar over the rows */
.L2tail:
        cmpq    %r10, %r11
        jae     .L2done
        leaq    (%rsi,%r11), %rbp
        xorq    %rbx, %rbx
        vxorpd  %xmm2, %xmm2, %xmm2
.L2trow:
        cmpq    %rdi, %rbx
        jae     .L2tfin
        vmovsd  (%rbp), %xmm3
        vmovsd  (%r14,%rbx,8), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    %r10, %rbp
        incq    %rbx
        jmp     .L2trow
.L2tfin:
        vmulsd  %xmm1, %xmm2, %xmm2             /* * beta */
        vmovsd  (%r13,%r11), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%r15,%r11), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3             /* + z[j] */
        vmovsd  %xmm3, (%r13,%r11)
        addq    $8, %r11
        jmp     .L2tail

.L2done:
        /* ==================================================================
           pass 3:  w[i] += alpha * sum_j A[i][j]*x[j]
           ================================================================== */
        movq    %r10, %rax
        andq    $-64, %rax                      /* end of the 8-column runs */
        movq    %rsi, %rbp
        xorq    %rbx, %rbx                      /* i = 0 */

.L3row:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %r11, %r11
.L3vec:
        cmpq    %rax, %r11
        jae     .L3vec4
        vmovupd (%rbp,%r11), %ymm4
        vmovupd (%r13,%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 32(%rbp,%r11), %ymm4
        vmovupd 32(%r13,%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $64, %r11
        jmp     .L3vec

        /* one 4-wide chunk at most */
.L3vec4:
        movq    %r10, %rdx
        subq    %r11, %rdx
        cmpq    $32, %rdx
        jb      .L3tail
        vmovupd (%rbp,%r11), %ymm4
        vmovupd (%r13,%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $32, %r11

        /* 0..3 leftover elements, scalar */
.L3tail:
        vxorpd  %xmm4, %xmm4, %xmm4
.L3t:
        cmpq    %r10, %r11
        jae     .L3red
        vmovsd  (%rbp,%r11), %xmm5
        vmovsd  (%r13,%r11), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        addq    $8, %r11
        jmp     .L3t

        /* horizontal reduction and w[i] update */
.L3red:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2             /* [s0, s1] */
        vpermilpd $1, %xmm2, %xmm5              /* [s1, s0] */
        vaddsd  %xmm5, %xmm2, %xmm2             /* total sum */
        vaddsd  %xmm4, %xmm2, %xmm2             /* + scalar tail */
        vmulsd  %xmm0, %xmm2, %xmm2             /* * alpha */
        vmovsd  (%r12,%rbx,8), %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, (%r12,%rbx,8)

        addq    %r10, %rbp
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L3row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
