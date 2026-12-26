/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x)
 *
 * System V x86-64 calling convention:
 *   %rdi = m
 *   %rsi = n
 *   %rdx = A
 *   %rcx = x
 *   %r8  = y
 *   %r9  = tmp
 */

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %rbx      /* rbx = x */
    movq    %r8,  %r15      /* r15 = y */
    /* tmp is in %r9 */

    /*
     * Step 1: tmp = A * x
     * tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     */
    movq    %r13, %rcx      /* rcx = n, inner loop counter */
    cmpq    $1, %rcx
    jl      1f              /* if n < 1, skip (but n >= 1 per spec) */

    movq    %r12, %rdi      /* rdi = m, outer loop counter */
    /* Outer loop: for i = 0 to m-1 */
    movq    $0, %rax        /* rax = i */

outer_loop:
    /* Initialize accumulator for tmp[i] */
    xorpd   %xmm0, %xmm0

    /* Inner loop: for j = 0 to n-1 */
    movq    %rax, %rdi
    imulq   %r13, %rdi      /* rdi = i * n */
    addq    %r14, %rdi      /* rdi = &A[i*n] */
    lea     (%rbx), %rsi    /* rsi = x */

    movq    %r13, %rcx      /* rcx = n */

inner_loop:
    movsd   (%rdi), %xmm1   /* load A[i*n + j] */
    addq    $8, %rdi
    movsd   (%rsi), %xmm2   /* load x[j] */
    addq    $8, %rsi
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    decq    %rcx
    jnz     inner_loop

    /* Store tmp[i] */
    movsd   %xmm0, (%r9, %rax, 8)
    addq    $1, %rax
    decq    %r12
    jnz     outer_loop

1:
    /*
     * Step 2: y = A^T * tmp
     * y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
     */
    movq    %r13, %rdi      /* rdi = n, outer loop counter (over j) */
    movq    $0, %rax        /* rax = j */

outer_loop2:
    /* Initialize accumulator for y[j] */
    xorpd   %xmm0, %xmm0

    /* Inner loop: for i = 0 to m-1 */
    movq    %r12, %rcx      /* rcx = m */
    movq    $0, %rbx        /* rbx = i */
    /* We need to access A[i*n + j] for each i */
    /* j is in %rax */

inner_loop2:
    /* Compute index = rbx * r13 + rax */
    movq    %rbx, %rdi
    imulq   %r13, %rdi
    addq    %rax, %rdi
    addq    %r14, %rdi      /* rdi = &A[i*n + j] */

    movsd   (%rdi), %xmm1   /* A[i*n + j] */
    movsd   (%r9, %rbx, 8), %xmm2  /* tmp[i] */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $1, %rbx
    decq    %rcx
    jnz     inner_loop2

    /* Store y[j] */
    movsd   %xmm0, (%r15, %rax, 8)
    addq    $1, %rax
    decq    %rdi
    jnz     outer_loop2

    /* Epilogue */
    leave
    ret

    .size atax, .-atax
