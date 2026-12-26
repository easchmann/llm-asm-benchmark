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
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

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
    movapd  %xmm0, %xmm6    /* save alpha */
    movapd  %xmm1, %xmm7    /* save beta */

    /* Check if n == 0 */
    testq   %r14, %r14
    jz      .Ldone

    movq    $0, %r13        /* i = 0 */

.Louter_loop:
    movq    $0, %rbx        /* j = 0 */

    /* If i < 0 we'd skip, but i starts at 0 so always at least j=0 when i>=0 */
    cmpq    $0, %r13
    jl      .Lnext_i

.Linner_j_loop:
    /* Compute row pointers:
       A[i] = A + i*m doubles
       A[j] = A + j*m doubles
     */
    movq    %r13, %r8
    imulq   %r15, %r8           /* r8 = i*m */
    leaq    (%r12, %r8, 8), %r8 /* r8 = &A[i][0] */

    movq    %rbx, %r9
    imulq   %r15, %r9           /* r9 = j*m */
    leaq    (%r12, %r9, 8), %r9 /* r9 = &A[j][0] */

    /* Compute dot product of row i and row j of A, length m */
    /* Use SSE2 to process 2 doubles at a time */
    xorpd   %xmm4, %xmm4        /* accumulator */

    movq    $0, %r10            /* k = 0 */

.Lk_loop:
    movq    %r15, %r11
    subq    %r10, %r11          /* r11 = m - k */
    testq   %r11, %r11
    jle     .Lk_done

    /* If at least 2 elements left, process 2 at a time */
    cmpq    $2, %r11
    jl      .Lk_tail

    movlpd  (%r8, %r10, 8), %xmm0
    movlpd  (%r9, %r10, 8), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm4
    addq    $2, %r10
    jmp     .Lk_loop

.Lk_tail:
    /* 1 element left */
    movsd   (%r8, %r10, 8), %xmm0
    movsd   (%r9, %r10, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm4
    addq    $1, %r10

.Lk_done:
    /* Sum the two halves of xmm4 */
    /* xmm4 = [a, b] where a is low double, b is high double */
    movhlps %xmm4, %xmm0
    addsd   %xmm0, %xmm4
    /* xmm4 now has the dot product in the low double */

    /* Compute C[i][j] = beta * C[i][j] + alpha * dot */
    /* C[i][j] is at C + (i*n + j) doubles, byte offset = (i*n + j) * 8 */
    movq    %r13, %r8
    imulq   %r14, %r8           /* r8 = i*n */
    addq    %rbx, %r8           /* r8 = i*n + j */
    leaq    (%rbp, %r8, 8), %r8 /* r8 = &C[i][j] */

    movsd   (%r8), %xmm0        /* xmm0 = C[i][j] */
    mulsd   %xmm7, %xmm0        /* xmm0 = beta * C[i][j] */
    mulsd   %xmm6, %xmm4        /* xmm4 = alpha * dot */
    addsd   %xmm4, %xmm0        /* xmm0 = beta*C[i][j] + alpha*dot */
    movsd   %xmm0, (%r8)        /* C[i][j] = result */

    /* Next j */
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jle     .Linner_j_loop

.Lnext_i:
    addq    $1, %r13
    cmpq    %r14, %r13
    jl      .Louter_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
