/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y[i] = sum_{j=0}^{i} L[i*n + j] * x[j] for i = 0..n-1
 * L is n x n row-major, lower triangular (including diagonal).
 *
 * System V ABI x86-64:
 *   %rdi = n
 *   %rsi = L
 *   %rdx = x
 *   %rcx = y
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save input arguments to callee-saved registers */
    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = L */
    movq    %rdx, %r14      /* r14 = x */
    movq    %rcx, %r15      /* r15 = y */

    /* If n <= 0, nothing to do (though n >= 1 per spec) */
    testq   %r12, %r12
    jle     .Ldone

    /* Outer loop: for i = 0 to n-1 */
    xorq    %rax, %rax      /* rax = i */

.Louter_loop:
    /* Compute y[i] = dot(L[i][0..i], x[0..i]) */
    /* Number of terms = i + 1 */
    leaq    1(%rax), %rbx   /* rbx = count = i + 1 */

    /* Pointers to L[i][0] and x[0] */
    leaq    (%r13, %rax, 8), %r8   /* r8 = &L[i*n] */
    movq    %r14, %r9              /* r9 = &x[0] */

    /* Scalar inner loop for the dot product */
    xorq    %r10, %r10        /* r10 = j = 0 */
    xorpd   %xmm0, %xmm0      /* reset accumulator */

.Lscalar_loop:
    cmpq    %rbx, %r10
    jae     .Lscalar_done

    /* Load L[i*n + j] */
    movsd   (%r8, %r10, 8), %xmm1   /* L[i*n + j] */
    /* Load x[j] */
    movsd   (%r14, %r10, 8), %xmm2  /* x[j] */
    /* Multiply */
    mulsd   %xmm2, %xmm1
    /* Add to accumulator */
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Store y[i] = xmm0 */
    movsd   %xmm0, (%r15, %rax, 8)

    /* Next row */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
