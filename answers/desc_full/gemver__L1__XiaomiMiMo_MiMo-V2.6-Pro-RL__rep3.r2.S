/*
 * gemver - x86-64, System V AMD64 ABI (Linux), GNU assembler, AT&T syntax
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * A is row-major: A[i][j] = A[i*n + j].
 *
 * Entry (System V):
 *   rdi = n,  xmm0 = alpha, xmm1 = beta,
 *   rsi = A,  rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
 *
 * Every value is computed in exactly the order given in the
 * specification:
 *   A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    = x[i] + beta * (sum_j A[j][i]*y[j]),  j = 0..n-1
 *   x[i]    = x[i] + z[i]
 *   w[i]    = w[i] + alpha * (sum_j A[i][j]*x[j]), j = 0..n-1
 *
 * SSE2 only, no calls to other functions, no AVX-512.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        /* ---- local frame ----------------------------------------------
         *  0(%rsp): A       8(%rsp): u1     16(%rsp): v1     24(%rsp): u2
         * 32(%rsp): v2     40(%rsp): w     48(%rsp): x      56(%rsp): y
         * 64(%rsp): z      72(%rsp): alpha 80(%rsp): beta
         */
        movq    %rsi, 0(%rsp)           /* A  */
        movq    %rdx, 8(%rsp)           /* u1 */
        movq    %rcx, 16(%rsp)          /* v1 */
        movq    %r8,  24(%rsp)          /* u2 */
        movq    %r9,  32(%rsp)          /* v2 */
        movq    16(%rbp), %rax
        movq    %rax, 40(%rsp)          /* w  */
        movq    24(%rbp), %rax
        movq    %rax, 48(%rsp)          /* x  */
        movq    32(%rbp), %rax
        movq    %rax, 56(%rsp)          /* y  */
        movq    40(%rbp), %rax
        movq    %rax, 64(%rsp)          /* z  */
        movsd   %xmm0, 72(%rsp)         /* alpha */
        movsd   %xmm1, 80(%rsp)         /* beta  */

        movq    %rdi, %r13              /* r13 = n (never clobbered) */
        testq   %r13, %r13
        jle     .Ldone
        movq    %r13, %r10
        shlq    $3, %r10                /* r10 = 8*n = row stride (bytes) */

        /* ==============================================================
         * Phase 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
         * ==============================================================
         */
        movq    0(%rsp), %r15           /* r15 = &A[i][0] (row cursor) */
        movq    8(%rsp), %r11           /* r11 = &u1[i]                */
        movq    24(%rsp), %r12          /* r12 = &u2[i]                */
        movq    16(%rsp), %rbx          /* rbx = &v1[0]                */
        movq    32(%rsp), %r14          /* r14 = &v2[0]                */
        movq    %r13, %rax              /* i counter = n               */
.L1i:
        movsd   (%r11), %xmm2           /* u1[i]                       */
        movsd   (%r12), %xmm3           /* u2[i]                       */
        movq    %r15, %rdi              /* &A[i][0]                    */
        movq    %rbx, %rsi              /* &v1[0]                      */
        movq    %r14, %rdx              /* &v2[0]                      */
        movq    %r13, %rcx              /* j counter = n               */
.L1j:
        movsd   (%rsi), %xmm0           /* v1[j]                       */
        mulsd   %xmm2, %xmm0            /* u1[i]*v1[j]                 */
        addsd   (%rdi), %xmm0           /* A[i][j] + u1[i]*v1[j]       */
        movsd   (%rdx), %xmm1           /* v2[j]                       */
        mulsd   %xmm3, %xmm1            /* u2[i]*v2[j]                 */
        addsd   %xmm1, %xmm0            /* (A + u1*v1) + u2*v2         */
        movsd   %xmm0, (%rdi)           /* A[i][j] = ...               */
        addq    $8, %rdi
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .L1j
        addq    $8, %r11                /* u1[i+1] */
        addq    $8, %r12                /* u2[i+1] */
        addq    %r10, %r15              /* next row of A */
        decq    %rax
        jnz     .L1i

        /* ==============================================================
         * Phase 2:  x[i] = x[i] + beta * sum_j A[j][i]*y[j]
         * ==============================================================
         */
        movq    0(%rsp), %r15           /* A base */
        movq    48(%rsp), %r11          /* x base */
        movq    56(%rsp), %r12          /* y base */
        movsd   80(%rsp), %xmm4         /* beta */
        xorl    %eax, %eax              /* i = 0 */
.L2i:
        leaq    (%r15,%rax,8), %rdi     /* &A[0][i] (column i) */
        movq    %r12, %rsi              /* &y[0]               */
        pxor    %xmm0, %xmm0            /* s = 0               */
        movq    %r13, %rcx              /* j = 0..n-1          */
.L2j:
        movsd   (%rdi), %xmm1           /* A[j][i]             */
        mulsd   (%rsi), %xmm1           /* A[j][i]*y[j]        */
        addsd   %xmm1, %xmm0            /* s += ...            */
        addq    %r10, %rdi              /* next row (A[j+1][i])*/
        addq    $8, %rsi                /* y[j+1]              */
        decq    %rcx
        jnz     .L2j
        mulsd   %xmm4, %xmm0            /* beta * s            */
        addsd   (%r11,%rax,8), %xmm0    /* x[i] + beta*s       */
        movsd   %xmm0, (%r11,%rax,8)    /* x[i] = ...          */
        incq    %rax
        cmpq    %r13, %rax
        jne     .L2i

        /* ==============================================================
         * Phase 3:  x[i] = x[i] + z[i]
         * ==============================================================
         */
        movq    48(%rsp), %rdi          /* x */
        movq    64(%rsp), %rsi          /* z */
        movq    %r13, %rcx
.L3:
        movsd   (%rdi), %xmm0
        addsd   (%rsi), %xmm0           /* x[i] + z[i] */
        movsd   %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .L3

        /* ==============================================================
         * Phase 4:  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
         * ==============================================================
         */
        movq    0(%rsp), %r15           /* row cursor (A) */
        movq    48(%rsp), %r11          /* x base (x[j])  */
        movq    40(%rsp), %r12          /* w base         */
        movsd   72(%rsp), %xmm4         /* alpha          */
        xorl    %eax, %eax              /* i = 0          */
.L4i:
        movq    %r15, %rdi              /* &A[i][0]       */
        movq    %r11, %rsi              /* &x[0]          */
        pxor    %xmm0, %xmm0            /* s = 0          */
        movq    %r13, %rcx              /* j = 0..n-1     */
.L4j:
        movsd   (%rdi), %xmm1           /* A[i][j]        */
        mulsd   (%rsi), %xmm1           /* A[i][j]*x[j]   */
        addsd   %xmm1, %xmm0            /* s += ...       */
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .L4j
        mulsd   %xmm4, %xmm0            /* alpha * s      */
        addsd   (%r12,%rax,8), %xmm0    /* w[i] + alpha*s */
        movsd   %xmm0, (%r12,%rax,8)    /* w[i] = ...     */
        addq    %r10, %r15              /* next row of A  */
        incq    %rax
        cmpq    %r13, %rax
        jne     .L4i

.Ldone:
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
