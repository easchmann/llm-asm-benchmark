/*  void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x, const double *y, const double *z)
 *
 *  SysV AMD64: n = rdi, alpha = xmm0, beta = xmm1, A = rsi, u1 = rdx,
 *              v1 = rcx, u2 = r8, v2 = r9,
 *              w,x,y,z on the stack.
 *
 *  A is n x n row-major.
 *
 *  1) A += u1*v1^T + u2*v2^T
 *  2) x += beta*A^T*y + z
 *  3) w += alpha*A*x
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp               /* scratch + spill of alpha, beta */

        vmovsd  %xmm0, (%rsp)           /* alpha */
        vmovsd  %xmm1, 8(%rsp)          /* beta  */

        movq    %rdi, %r14              /* r14 = n  (kept for the whole function) */
        movq    %rsi, %r15              /* r15 = A base                             */
        movq    %rdi, %rbp
        shlq    $3, %rbp                /* rbp = row stride in bytes = 8*n          */

        /* stack arguments after 6 pushes and the 32 byte frame:
           88(%rsp) = w, 96(%rsp) = x, 104(%rsp) = y, 112(%rsp) = z */

        /* ==================== phase 1 ====================
           A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]

           rdx = u1 (advances)   r8 = u2 (advances)
           rcx = v1 base         r9  = v2 base
           rsi = row of A (advances)  rdi = row counter
        */
        movq    %r15, %rsi
        movq    %r14, %rdi

        .p2align 4
L1_row:
        vbroadcastsd (%rdx), %ymm0      /* u1[i] broadcast */
        vbroadcastsd (%r8), %ymm1       /* u2[i] broadcast */

        movq    %rsi, %rax              /* A row pointer copy  */
        movq    %rcx, %r10              /* v1 pointer          */
        movq    %r9, %r11               /* v2 pointer          */
        movq    %r14, %r12
        shrq    $2, %r12                /* n / 4               */
        testq   %r12, %r12
        je      L1_tail

        .p2align 4
L1_vec:
        vmovupd (%r10), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2     /* u1[i] * v1[j:j+4] */
        vmovupd (%r11), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3     /* u2[i] * v2[j:j+4] */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd (%rax), %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %r10
        addq    $32, %r11
        decq    %r12
        jnz     L1_vec

L1_tail:
        movq    %r14, %r12
        andq    $3, %r12
        je      L1_next

L1_tloop:
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%rax), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %r10
        addq    $8, %r11
        decq    %r12
        jnz     L1_tloop

L1_next:
        addq    %rbp, %rsi              /* next row of A */
        addq    $8, %rdx                /* u1[i++]       */
        addq    $8, %r8                 /* u2[i++]       */
        decq    %rdi
        jnz     L1_row

        /* ==================== phase 2 ====================
           x[j] += beta * sum_i A[i][j]*y[i];  then x[j] += z[j]

           Rows are traversed once and every product is added straight
           to x, so A is streamed with unit stride.

           r13 = x base, r12 = y (advances), rsi = row of A,
           rdi = row counter
        */
        vbroadcastsd 8(%rsp), %ymm10    /* beta broadcast */
        movq    96(%rsp), %r13          /* x base   */
        movq    104(%rsp), %r12         /* y        */
        movq    %r15, %rsi
        movq    %r14, %rdi

        .p2align 4
L2_row:
        vbroadcastsd (%r12), %ymm6      /* y[i]               */
        vmulpd  %ymm10, %ymm6, %ymm6    /* beta * y[i]        */

        movq    %r13, %rax              /* x pointer copy     */
        movq    %rsi, %r11              /* A row pointer copy */
        movq    %r14, %r10
        shrq    $2, %r10
        testq   %r10, %r10
        je      L2_tail

        .p2align 4
L2_vec:
        vmovupd (%rax), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %r11
        decq    %r10
        jnz     L2_vec

L2_tail:
        movq    %r14, %r10
        andq    $3, %r10
        je      L2_next

L2_tloop:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %r11
        decq    %r10
        jnz     L2_tloop

L2_next:
        addq    %rbp, %rsi
        addq    $8, %r12
        decq    %rdi
        jnz     L2_row

        /* x[j] += z[j] */
        movq    112(%rsp), %r12         /* z base */
        movq    %r13, %rax              /* x base */
        movq    %r14, %r10
        shrq    $2, %r10
        testq   %r10, %r10
        je      L2z_tail

        .p2align 4
L2z_vec:
        vmovupd (%rax), %ymm4
        vmovupd (%r12), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rax)
        addq    $32, %rax
        addq    $32, %r12
        decq    %r10
        jnz     L2z_vec

L2z_tail:
        movq    %r14, %r10
        andq    $3, %r10
        je      L2z_done

L2z_tloop:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r12), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %r12
        decq    %r10
        jnz     L2z_tloop

L2z_done:

        /* ==================== phase 3 ====================
           w[i] += alpha * sum_j A[i][j]*x[j]

           Two 4-lane accumulators (8 doubles per iteration) are used
           for the vectorizable part; the remaining tail is summed in a
           separate accumulator to avoid clobbering the vector lanes.
        */
        vbroadcastsd (%rsp), %ymm10     /* alpha broadcast */
        movq    88(%rsp), %rbx          /* w pointer       */
        movq    96(%rsp), %r13          /* x base          */
        movq    %r15, %rsi              /* A row pointer   */
        movq    %r14, %rdi              /* row counter     */

        .p2align 4
L3_row:
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6     /* tail accumulator */

        movq    %rsi, %r11
        movq    %r13, %rax
        movq    %r14, %r10
        shrq    $3, %r10                /* n / 8 */
        testq   %r10, %r10
        je      L3_tail

        .p2align 4
L3_vec:
        vmovupd (%r11), %ymm2
        vmovupd (%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%r11), %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $64, %r11
        addq    $64, %rax
        decq    %r10
        jnz     L3_vec

L3_tail:
        movq    %r14, %r10
        andq    $7, %r10
        je      L3_red

L3_tloop:
        vmovsd  (%r11), %xmm2
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %r11
        addq    $8, %rax
        decq    %r10
        jnz     L3_tloop

L3_red:
        vaddpd   %ymm5, %ymm4, %ymm4            /* 4 partial sums  */
        vextractf128 $1, %ymm4, %xmm2           /* 2 partial sums  */
        vaddpd   %xmm2, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm2
        vaddsd   %xmm2, %xmm4, %xmm7            /* full vector sum */
        vaddsd   %xmm6, %xmm7, %xmm7            /* + tail          */
        vmulsd   (%rsp), %xmm7, %xmm7           /* * alpha         */
        vmovsd   (%rbx), %xmm2
        vaddsd   %xmm7, %xmm2, %xmm2
        vmovsd   %xmm2, (%rbx)                  /* w[i]            */

        addq    %rbp, %rsi
        addq    $8, %rbx
        decq    %rdi
        jnz     L3_row

        /* epilogue */
        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
