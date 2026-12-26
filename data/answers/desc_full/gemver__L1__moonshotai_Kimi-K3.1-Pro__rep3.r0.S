        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $40, %rsp

        /*
         * Register arguments:
         *   rdi = n, xmm0 = alpha, xmm1 = beta
         *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
         * Stack arguments, relative to rbp:
         *   16 = w, 24 = x, 32 = y, 40 = z
         */
        movq    %rdi, %r12              /* r12 = n */
        movq    %rsi, %r13              /* r13 = A */
        movq    %rdx, %r14              /* r14 = u1 */
        movq    %rcx, %r15              /* r15 = v1 */
        movq    %r8,  %rbx              /* rbx = u2 */
        movapd  %xmm0, %xmm14           /* xmm14 = alpha */
        movapd  %xmm1, %xmm15           /* xmm15 = beta */

        movq    %r9, -48(%rbp)          /* v2 */
        movq    16(%rbp), %rax
        movq    %rax, -56(%rbp)         /* w */
        movq    24(%rbp), %rax
        movq    %rax, -64(%rbp)         /* x */
        movq    32(%rbp), %rax
        movq    %rax, -72(%rbp)         /* y */
        movq    40(%rbp), %rax
        movq    %rax, -80(%rbp)         /* z */

        movq    %r12, %r10
        shlq    $3, %r10                /* r10 = n * sizeof(double) */

        /*
         * A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
         */
        movq    %r13, %r9               /* r9 = current row of A */
        movq    -48(%rbp), %r11         /* r11 = v2 */
        xorl    %r8d, %r8d              /* i = 0 */

.Lupdate_A_rows:
        movsd   (%r14,%r8,8), %xmm2     /* u1[i] */
        movsd   (%rbx,%r8,8), %xmm3     /* u2[i] */
        xorl    %ecx, %ecx              /* j = 0 */

.Lupdate_A_columns:
        movsd   (%r9,%rcx,8), %xmm0     /* A[i][j] */

        movsd   (%r15,%rcx,8), %xmm4
        mulsd   %xmm2, %xmm4            /* u1[i] * v1[j] */
        addsd   %xmm4, %xmm0

        movsd   (%r11,%rcx,8), %xmm4
        mulsd   %xmm3, %xmm4            /* u2[i] * v2[j] */
        addsd   %xmm4, %xmm0

        movsd   %xmm0, (%r9,%rcx,8)

        incq    %rcx
        cmpq    %r12, %rcx
        jl      .Lupdate_A_columns

        addq    %r10, %r9               /* next row of A */
        incq    %r8
        cmpq    %r12, %r8
        jl      .Lupdate_A_rows

        /*
         * x[i] += beta * sum_j(A[j][i] * y[j])
         */
        movq    -72(%rbp), %r9          /* r9 = y */
        xorl    %r8d, %r8d              /* i = 0 */

.Lupdate_x_columns:
        pxor    %xmm0, %xmm0            /* sum = 0 */
        leaq    (%r13,%r8,8), %rax      /* &A[0][i] */
        xorl    %ecx, %ecx              /* j = 0 */

.Lupdate_x_sum:
        movsd   (%rax), %xmm2           /* A[j][i] */
        mulsd   (%r9,%rcx,8), %xmm2     /* A[j][i] * y[j] */
        addsd   %xmm2, %xmm0

        addq    %r10, %rax              /* &A[j+1][i] */
        incq    %rcx
        cmpq    %r12, %rcx
        jl      .Lupdate_x_sum

        mulsd   %xmm15, %xmm0           /* beta * sum */
        movq    -64(%rbp), %rdx         /* x */
        addsd   (%rdx,%r8,8), %xmm0
        movsd   %xmm0, (%rdx,%r8,8)

        incq    %r8
        cmpq    %r12, %r8
        jl      .Lupdate_x_columns

        /*
         * x[i] += z[i]
         */
        movq    -64(%rbp), %rdx         /* x */
        movq    -80(%rbp), %r9          /* z */
        xorl    %r8d, %r8d

.Ladd_z:
        movsd   (%rdx,%r8,8), %xmm0
        addsd   (%r9,%r8,8), %xmm0
        movsd   %xmm0, (%rdx,%r8,8)

        incq    %r8
        cmpq    %r12, %r8
        jl      .Ladd_z

        /*
         * w[i] += alpha * sum_j(A[i][j] * x[j])
         */
        movq    -64(%rbp), %r11         /* r11 = x */
        movq    %r13, %r9               /* r9 = current row of A */
        xorl    %r8d, %r8d              /* i = 0 */

.Lupdate_w_rows:
        pxor    %xmm0, %xmm0            /* sum = 0 */
        xorl    %ecx, %ecx              /* j = 0 */

.Lupdate_w_sum:
        movsd   (%r9,%rcx,8), %xmm2     /* A[i][j] */
        mulsd   (%r11,%rcx,8), %xmm2    /* A[i][j] * x[j] */
        addsd   %xmm2, %xmm0

        incq    %rcx
        cmpq    %r12, %rcx
        jl      .Lupdate_w_sum

        mulsd   %xmm14, %xmm0           /* alpha * sum */
        movq    -56(%rbp), %rdx         /* w */
        addsd   (%rdx,%r8,8), %xmm0
        movsd   %xmm0, (%rdx,%r8,8)

        addq    %r10, %r9               /* next row of A */
        incq    %r8
        cmpq    %r12, %r8
        jl      .Lupdate_w_rows

        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
