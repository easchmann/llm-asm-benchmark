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
    jle     .Ltrmv_done

    /* Outer loop: for i = 0 to n-1 */
    xorq    %rax, %rax      /* rax = i */

.Ltrmv_outer:
    /* i is in %rax */
    
    /* Compute base pointer for L row i: L + i*n doubles = L + i*n*8 bytes */
    /* We need i*n, so multiply rax (i) by r12 (n) */
    movq    %rax, %rbx
    mulq    %r12            /* rdx:rax = rbx * r12, rax = i*n (low 64 bits) */
    leaq    (%r13, %rax, 8), %r8  /* r8 = &L[i][0] */
    
    /* count = i + 1 (number of elements in this row's lower triangle) */
    leaq    1(%rax), %rbx   /* rbx = i + 1 */
    
    /* Initialize accumulator to 0.0 */
    xorpd   %xmm0, %xmm0
    
    /* Scalar loop: for j = 0 to i */
    xorq    %r10, %r10      /* r10 = j */
    
.Ltrmv_inner:
    /* Load L[i][j] */
    movsd   (%r8, %r10, 8), %xmm1
    /* Load x[j] */
    movsd   (%r14, %r10, 8), %xmm2
    /* Multiply */
    mulsd   %xmm2, %xmm1
    /* Add to accumulator */
    addsd   %xmm1, %xmm0
    
    incq    %r10
    cmpq    %rbx, %r10
    jl      .Ltrmv_inner
    
    /* Store y[i] */
    movsd   %xmm0, (%r15, %rax, 8)
    
    /* Next row */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Ltrmv_outer

.Ltrmv_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
