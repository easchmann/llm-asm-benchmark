/* Cholesky factorization of a symmetric positive definite matrix.
 * Overwrites the lower triangle of A (including diagonal) with L.
 * Returns 0 on success, or k+1 where k is the first index for which
 * the leading (k+1)x(k+1) block is not positive definite.
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = n (long)
 *   rsi = A (double*)
 *
 * Matrix A is n x n, row-major: element (i,j) at A[i*n + j].
 * Only the lower triangle (i >= j) is read; the upper triangle is untouched.
 */
.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Zero constant in xmm7 for comparisons */
    vxorpd  %xmm7, %xmm7, %xmm7

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* A */
    xorq    %rbx, %rbx          /* k = 0 */

outer_loop:
    cmpq    %rbx, %r12
    jge     success             /* k >= n -> done */

    /* Compute row_k_ptr = &A[k][0] */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r14 /* r14 = row_k_ptr */

    /* Compute sum of squares of row k[0..k-1] */
    vxorpd  %xmm0, %xmm0, %xmm0 /* sum = 0 (scalar) */
    testq   %rbx, %rbx
    jz      diagonal_ready      /* k == 0 -> no sum needed */

    /* Vectorized sum of squares */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r15, %r15          /* i = 0 */

sum_sq_loop:
    cmpq    %r15, %rbx
    jge     sum_sq_done
    leaq    4(%r15), %rax
    cmpq    %rax, %rbx
    jg      sum_sq_scalar       /* fewer than 4 elements left */

    vmovupd (%r14,%r15,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r15
    jmp     sum_sq_loop

sum_sq_scalar:
    movsd   (%r14,%r15,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r15
    cmpq    %r15, %rbx
    jl      sum_sq_scalar

sum_sq_done:
    /* Horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

diagonal_ready:
    /* diagonal element A[k][k] */
    movsd   (%r14,%rbx,8), %xmm1
    subsd   %xmm0, %xmm1        /* xmm1 = A[k][k] - sum */
    ucomisd %xmm7, %xmm1        /* compare with 0 */
    jbe     not_positive_definite
    sqrtsd  %xmm1, %xmm1        /* L[k][k] = sqrt(...) */
    movsd   %xmm1, (%r14,%rbx,8) /* store L[k][k] */
    movapd  %xmm1, %xmm6        /* save L[k][k] in xmm6 */

    /* Loop over rows j = k+1 .. n-1 */
    leaq    1(%rbx), %r15       /* j = k+1 */
    cmpq    %r15, %r12
    jge     next_k

j_loop:
    /* row_j_ptr = &A[j][0] */
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdx

    /* Dot product of row_j[0..k-1] and row_k[0..k-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi          /* i = 0 */

dot_loop:
    cmpq    %rsi, %rbx
    jge     dot_done
    leaq    4(%rsi), %rax
    cmpq    %rax, %rbx
    jg      dot_scalar

    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%r14,%rsi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    jmp     dot_loop

dot_scalar:
    movsd   (%rdx,%rsi,8), %xmm1
    mulsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    cmpq    %rsi, %rbx
    jl      dot_scalar

dot_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* L[j][k] = (A[j][k] - sum) / L[k][k] */
    movsd   (%rdx,%rbx,8), %xmm1
    subsd   %xmm0, %xmm1
    divsd   %xmm6, %xmm1
    movsd   %xmm1, (%rdx,%rbx,8)

    incq    %r15
    cmpq    %r15, %r12
    jl      j_loop

next_k:
    incq    %rbx
    jmp     outer_loop

not_positive_definite:
    leaq    1(%rbx), %rax       /* return k+1 */
    jmp     cleanup

success:
    xorq    %rax, %rax          /* return 0 */

cleanup:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
