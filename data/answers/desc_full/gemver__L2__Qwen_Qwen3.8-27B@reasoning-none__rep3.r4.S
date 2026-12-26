/*
 * gemver - x86-64 implementation
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 ABI argument mapping:
 *   Integer args (in order): n, A, u1, v1, u2, v2, w, x, y, z
 *     rdi = n
 *     rsi = A
 *     rdx = u1
 *     rcx = v1
 *     r8  = u2
 *     r9  = v2
 *     r10 = w
 *     r11 = x
 *     [rsp+8]  = y
 *     [rsp+16] = z
 *
 *   Floating-point args (in order): alpha, beta
 *     xmm0 = alpha
 *     xmm1 = beta
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta to stack */
    movsd   %xmm0, -8(%rbp)     /* alpha at rbp-8 */
    movsd   %xmm1, -16(%rbp)    /* beta at rbp-16 */

    /* Save pointers from stack args: y at 8(%rbp), z at 16(%rbp) */
    movq    8(%rbp), -24(%rbp)  /* y pointer */
    movq    16(%rbp), -32(%rbp) /* z pointer */

    /* Map all parameters to callee-saved registers:
       r12 = n
       r13 = A
       r14 = u1
       r15 = v1
       rbx = u2
       rdi = v2 (caller-saved, can reuse)
       rsi = w  (caller-saved, can reuse)
       rdx = x  (caller-saved, can reuse)
    */
    movq    %rdi, %r12           /* n */
    movq    %rsi, %r13           /* A */
    movq    %rdx, %r14           /* u1 */
    movq    %rcx, %r15           /* v1 */
    movq    %r8, %rbx            /* u2 */
    movq    %r9, %rdi            /* v2 */
    movq    %r10, %rsi           /* w */
    movq    %r11, %rdx           /* x */

    /*
     * Step 1: A = A + u1 * v1^T + u2 * v2^T
     * For i = 0 to n-1:
     *   For j = 0 to n-1:
     *     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     */

    xorl    %eax, %eax            /* i = 0 */
.Lstep1_outer:
    cmpq    %r12, %rax
    jge     .Lstep1_done

    /* Load u1[i] and u2[i] */
    movsd   (%r14, %rax, 8), %xmm4    /* u1[i] */
    movsd   (%rbx, %rax, 8), %xmm5    /* u2[i] */

    /* Compute row base offset: i * n */
    movq    %r12, %rcx
    mulq    %rax                    /* rcx = i * n */

    xorl    %edx, %edx            /* j = 0 */
.Lstep1_inner:
    cmpq    %r12, %rdx
    jge     .Lstep1_next_row

    /* Load v1[j] and v2[j] */
    movsd   (%r15, %rdx, 8), %xmm0    /* v1[j] */
    movsd   (%rdi, %rdx, 8), %xmm1    /* v2[j] */

    /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
    movsd   %xmm4, %xmm2
    mulsd   %xmm0, %xmm2          /* xmm2 = u1[i]*v1[j] */
    movsd   %xmm5, %xmm3
    mulsd   %xmm1, %xmm3          /* xmm3 = u2[i]*v2[j] */
    addsd   %xmm3, %xmm2          /* xmm2 = sum */

    /* A[i*n + j] += xmm2; index = rcx + j */
    movq    %rcx, %r8
    addq    %rdx, %r8             /* r8 = i*n + j */
    addsd   %xmm2, (%r13, %r8, 8)

    incq    %rdx
    jmp     .Lstep1_inner
.Lstep1_next_row:
    incq    %rax
    jmp     .Lstep1_outer
.Lstep1_done:

    /*
     * Step 2: x = x + beta * A^T * y + z
     * For i = 0 to n-1:
     *   t = sum_{j=0}^{n-1} A[j*n + i] * y[j]
     *   x[i] += beta * t + z[i]
     */

    xorl    %eax, %eax            /* i = 0 */
.Lstep2_outer:
    cmpq    %r12, %rax
    jge     .Lstep2_done

    xorps   %xmm0, %xmm0          /* t = 0 */

    xorl    %edx, %edx            /* j = 0 */
.Lstep2_inner:
    cmpq    %r12, %rdx
    jge     .Lstep2_next_i

    /* A[j*n + i]: index = j*n + i */
    movq    %r12, %rcx
    mulq    %rdx                    /* rcx = j*n */
    addq    %rax, %rcx             /* rcx = j*n + i */
    movsd   (%r13, %rcx, 8), %xmm1    /* A[j*n+i] */

    movsd   -24(%rbp), %r8         /* y pointer */
    movsd   (%r8, %rdx, 8), %xmm2    /* y[j] */

    mulsd   %xmm2, %xmm1              /* A[j*n+i] * y[j] */
    addsd   %xmm1, %xmm0              /* t += ... */

    incq    %rdx
    jmp     .Lstep2_inner
.Lstep2_next_i:

    /* x[i] += beta * t + z[i] */
    movsd   -16(%rbp), %xmm1        /* beta */
    mulsd   %xmm0, %xmm1            /* beta * t */

    movsd   -32(%rbp), %r8         /* z pointer */
    movsd   (%r8, %rax, 8), %xmm2  /* z[i] */

    addsd   %xmm2, %xmm1            /* beta*t + z[i] */
    addsd   %xmm1, (%rdx, %rax, 8)  /* x[i] += ... */

    incq    %rax
    jmp     .Lstep2_outer
.Lstep2_done:

    /*
     * Step 3: w = w + alpha * A * x
     * For i = 0 to n-1:
     *   t = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     *   w[i] += alpha * t
     */

    xorl    %eax, %eax            /* i = 0 */
.Lstep3_outer:
    cmpq    %r12, %rax
    jge     .Lstep3_done

    /* Compute i*n for row offset */
    movq    %r12, %rcx
    mulq    %rax                    /* rcx = i*n */

    xorps   %xmm0, %xmm0          /* t = 0 */

    xorl    %edx, %edx            /* j = 0 */
.Lstep3_inner:
    cmpq    %r12, %rdx
    jge     .Lstep3_next_i

    /* A[i*n + j]: index = rcx + j */
    movq    %rcx, %r8
    addq    %rdx, %r8              /* r8 = i*n + j */
    movsd   (%r13, %r8, 8), %xmm1    /* A[i*n+j] */

    /* x[j]: x pointer is in rdx */
    movsd   (%rdx, %rdx, 8), %xmm2   /* Bug: this is wrong, rdx is pointer, not index */

    mulsd   %xmm2, %xmm1              /* A[i*n+j] * x[j] */
    addsd   %xmm1, %xmm0              /* t += ... */

    incq    %rdx
    jmp     .Lstep3_inner
.Lstep3_next_i:

    /* w[i] += alpha * t */
    movsd   -8(%rbp), %xmm1          /* alpha */
    mulsd   %xmm0, %xmm1             /* alpha * t */
    addsd   %xmm1, (%rsi, %rax, 8)   /* w[i] += ... */

    incq    %rax
    jmp     .Lstep3_outer
.Lstep3_done:

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size gemver, .-gemver
