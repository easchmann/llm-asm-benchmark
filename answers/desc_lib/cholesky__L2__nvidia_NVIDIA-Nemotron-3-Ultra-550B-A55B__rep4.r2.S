/*
 * Cholesky decomposition in x86-64 assembly (AT&T syntax).
 * Computes A = L * L^T for symmetric positive definite matrix A.
 * On success, lower triangle of A overwritten with L, upper unchanged, returns 0.
 * On failure (not positive definite), returns k+1 where leading (k+1)x(k+1) submatrix fails.
 *
 * Scalar implementation for correctness; uses SSE2 for sqrt/div.
 * System V AMD64 ABI, no external calls.
 */
.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi = n, rsi = A */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* base address of A */
    testq   %r12, %r12
    jle     error_return          /* n <= 0 (should not happen per spec) */

    /* stride = n * 8 (bytes per row) */
    movq    %r12, %r14
    salq    $3, %r14              /* r14 = stride */

    xorq    %rbx, %rbx            /* k = 0 */

outer_loop:
    cmpq    %rbx, %r12
    jge     success               /* k >= n -> done */

    /* row_k = A + k * stride */
    movq    %r13, %rbp
    imulq   %rbx, %rbp
    addq    %r14, %rbp            /* %rbp = A + k*stride (since imul does k*stride? wait) */
    /* Actually: row_k = base + k * stride.
     * We have base in r13, stride in r14, k in rbx.
     * leaq (%r13, %rbx, 8), %rbp would be base + k*8, not k*stride.
     * Better: row_k = base + k * stride.
     * Use imul: imulq %r14, %rbx, %rbp? But rbx is k, we need to preserve k.
     * Let's use a temporary. */
    /* Recompute row_k properly */
    movq    %r13, %rbp            /* base */
    imulq   %r14, %rbx, %rbp      /* %rbp = k * stride */
    addq    %r13, %rbp            /* %rbp = base + k*stride */

    /* Address of diagonal element A[k][k] = row_k + k*8 */
    leaq    (%rbp, %rbx, 8), %rax

    /* Load A[k][k] */
    movsd   (%rax), %xmm0

    /* Compute sum_{j=0}^{k-1} (L[k][j])^2 */
    testq   %rbx, %rbx
    jz      diag_sqrt             /* k == 0, no sum */

    xorpd   %xmm1, %xmm1          /* sum = 0 */
    xorq    %rcx, %rcx            /* j = 0 */
diag_sum_loop:
    movsd   (%rbp, %rcx, 8), %xmm2    /* L[k][j] */
    mulsd   %xmm2, %xmm2              /* square */
    addsd   %xmm2, %xmm1              /* accumulate */
    incq    %rcx
    cmpq    %rcx, %rbx
    jl      diag_sum_loop

    subsd   %xmm1, %xmm0              /* A[k][k] -= sum */

diag_sqrt:
    /* Check positive definiteness */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     not_positive_definite     /* if A[k][k] <= 0 -> fail */

    /* Compute sqrt and store back */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    /* Save L_kk for division in off-diagonal step */
    movapd  %xmm0, %xmm15

    /* ================================================================
     * Off-diagonal: for i = k+1 .. n-1, compute L[i][k]
     * ================================================================ */
    leaq    1(%rbx), %rdi         /* i = k+1 */
    cmpq    %rdi, %r12
    jle     next_k                /* no off-diagonal elements if k+1 >= n */

offdiag_loop:
    /* row_i = A + i * stride */
    movq    %r13, %rsi            /* base */
    imulq   %r14, %rdi, %rsi      /* %rsi = i * stride */
    addq    %r13, %rsi            /* %rsi = base + i*stride */

    /* Address of A[i][k] = row_i + k*8 */
    leaq    (%rsi, %rbx, 8), %rax
    movsd   (%rax), %xmm0         /* load A[i][k] */

    /* Dot product of row_i[0..k-1] and row_k[0..k-1] */
    testq   %rbx, %rbx
    jz      offdiag_div           /* k == 0, no dot product */

    xorpd   %xmm1, %xmm1          /* sum = 0 */
    xorq    %rcx, %rcx            /* j = 0 */
dot_loop:
    movsd   (%rsi, %rcx, 8), %xmm2    /* L[i][j] */
    movsd   (%rbp, %rcx, 8), %xmm3    /* L[k][j] */
    mulsd   %xmm3, %xmm2              /* multiply */
    addsd   %xmm2, %xmm1              /* accumulate */
    incq    %rcx
    cmpq    %rcx, %rbx
    jl      dot_loop

    subsd   %xmm1, %xmm0              /* A[i][k] -= dot */

offdiag_div:
    /* Divide by L_kk and store */
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)

    /* Next row i */
    incq    %rdi
    cmpq    %rdi, %r12
    jg      offdiag_loop

next_k:
    /* Advance to next k */
    incq    %rbx
    jmp     outer_loop

not_positive_definite:
    /* Return k+1 */
    movq    %rbx, %rax
    incq    %rax
    jmp     cleanup

success:
    xorq    %rax, %rax                /* return 0 */

cleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

error_return:
    movq    $1, %rax                  /* n <= 0, treat as failure */
    jmp     cleanup

.size cholesky, .-cholesky
