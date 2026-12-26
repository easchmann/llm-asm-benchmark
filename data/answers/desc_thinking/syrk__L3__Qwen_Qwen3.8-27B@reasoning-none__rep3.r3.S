/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Computes: C_lower = beta*C_lower + alpha * A * A^T
 *
 * C is n x n (row-major), A is n x m (row-major).
 * Only lower triangle (i >= j) of C is updated.
 *
 * System V ABI:
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 */

    .text
    .globl syrk
    .type syrk, @function

syrk:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /*
     * Arguments:
     *   %rdi = n
     *   %rsi = m
     *   %xmm0 = alpha
     *   %xmm1 = beta
     *   %rdx = C
     *   %rcx = A
     */
    movq    %rdi, %r14      /* n */
    movq    %rsi, %r15      /* m */
    movq    %rdx, %rbp      /* C */
    movq    %rcx, %r12      /* A */
    movapd  %xmm0, %xmm6    /* save alpha in xmm6 */
    movapd  %xmm1, %xmm7    /* save beta in xmm7 */

    /* Check if n == 0 */
    testq   %r14, %r14
    jz      .Ldone

    movq    $0, %r13        /* i = 0 */

.Louter_loop:
    /* Compute base pointer for row i of A: A + i*m */
    movq    %r13, %rbx
    imulq   %r15, %rbx           /* rbx = i*m */
    leaq    (%r12, %rbx, 8), %rbx /* rbx = &A[i][0] */

    /* Compute base pointer for row i of C: C + i*n */
    movq    %r13, %r8
    imulq   %r14, %r8           /* r8 = i*n */
    leaq    (%rbp, %r8, 8), %r8 /* r8 = &C[i][0] */

    /* j goes from 0 to i (lower triangle including diagonal) */
    movq    $0, %r9             /* j = 0 */

.Linner_j_loop:
    /* Compute base pointer for row j of A: A + j*m */
    movq    %r9, %r10
    imulq   %r15, %r10           /* r10 = j*m */
    leaq    (%r12, %r10, 8), %r10 /* r10 = &A[j][0] */

    /* Compute dot product of row i (rbx) and row j (r10) of A, length m */
    xorpd   %xmm4, %xmm4        /* accumulator = 0 */

    /* Save original row i pointer since we'll modify rbx */
    movq    %rbx, %r11          /* r11 = original &A[i][0] */

    movq    %r15, %rcx          /* rcx = m, loop counter */

.Lk_loop:
    testq   %rcx, %rcx
    jle     .Lk_done

    /* If at least 2 elements left, process 2 at a time */
    cmpq    $2, %rcx
    jl      .Lk_tail

    movlpd  (%rbx), %xmm0
    movlpd  (%r10), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm4
    addq    $16, %rbx
    addq    $16, %r10
    subq    $2, %rcx
    jmp     .Lk_loop

.Lk_tail:
    /* 1 element left */
    movsd   (%rbx), %xmm0
    movsd   (%r10), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4

.Lk_done:
    /* Sum the two halves of xmm4 */
    /* xmm4 = [a, b] where a is low double, b is high double */
    movhlps %xmm4, %xmm0
    addsd   %xmm0, %xmm4
    /* xmm4 now has the dot product in the low double */

    /* Compute C[i][j] = beta * C[i][j] + alpha * dot */
    /* C[i][j] is at r8 + j*8 */
    leaq    (%r8, %r9, 8), %rdx /* rdx = &C[i][j] */

    movsd   (%rdx), %xmm1
    mulsd   %xmm7, %xmm1        /* xmm1 = beta * C[i][j] */
    mulsd   %xmm6, %xmm4        /* xmm4 = alpha * dot */
    addsd   %xmm4, %xmm1        /* xmm1 = beta*C[i][j] + alpha*dot */
    movsd   %xmm1, (%rdx)       /* C[i][j] = result */

    /* Restore row i pointer for next j iteration */
    movq    %r11, %rbx          /* rbx = &A[i][0] */

    /* Next j */
    addq    $1, %r9
    cmpq    %r13, %r9
    jle     .Linner_j_loop

.Lnext_i:
    addq    $1, %r13
    cmpq    %r14, %r13
    jl      .Louter_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
