/*
 * cholesky(long n, double *A)  ->  long
 *
 * Computes the lower-triangular Cholesky factor L of the symmetric
 * positive-definite matrix A (n x n, row-major, only A[i][j] with i >= j
 * read) in place: on success A[i][j] == L[i][j] for i >= j (upper part
 * untouched), returns 0.  If round i (0-based) fails to have a positive
 * diagonal element, returns i + 1 and the matrix is left partly overwritten.
 *
 * Algorithm (scalar, row-oriented):
 *   for i in 0..n-1:
 *     row_i = &A[i*n]
 *     for j in 0..i:
 *       row_j = &A[j*n]
 *       s = row_i[j]
 *       for k in 0..j-1:
 *         s -= row_i[k] * row_j[k]
 *       if j == i:
 *         if s <= 0 -> return i+1
 *         row_i[j] = sqrt(s)
 *       else:
 *         row_i[j] = s / row_j[j]
 *   return 0
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses only SSE2 (movsd/mulsd/subsd/divsd/sqrtsd/ucomisd). No external calls.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

/*
 * Register allocation:
 *   rdi  n                      (kept for the whole call)
 *   rbx  A                      (callee-saved)
 *   r12  i                      (callee-saved)
 *   r13  j                      (callee-saved)
 *   r14  k                      (callee-saved)
 *   r8   row_i = A + i*n        (scratch)
 *   r9   row_j = A + j*n        (scratch)
 *   xmm0 running sum
 *   xmm1 temp
 */

cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        mov     %rsi, %rbx          /* rbx = A */
        xor     %r12d, %r12d        /* i = 0 */

.Lrow_loop:
        /* row_i = A + i*n */
        mov     %r12, %rax
        imul    %rdi, %rax
        lea     (%rbx,%rax,8), %r8

        xor     %r13d, %r13d        /* j = 0 */

.Lcol_loop:
        /* row_j = A + j*n */
        mov     %r13, %rax
        imul    %rdi, %rax
        lea     (%rbx,%rax,8), %r9

        /* s (xmm0) = A[i][j] = row_i[j] */
        movsd   (%r8,%r13,8), %xmm0

        /* k-loop: s -= A[i][k] * A[j][k] for k in 0..j-1 */
        test    %r13, %r13
        jz      .Lk_done            /* j == 0 -> empty loop */
        xor     %r14d, %r14d        /* k = 0 */
.Lk_loop:
        movsd   (%r8,%r14,8), %xmm1 /* A[i][k] */
        mulsd   (%r9,%r14,8), %xmm1 /* * A[j][k] */
        subsd   %xmm1, %xmm0
        inc     %r14
        cmp     %r13, %r14
        jl      .Lk_loop
.Lk_done:
        cmp     %r13, %r12          /* j == i ? */
        je      .Ldiag

        /* off-diagonal: A[i][j] = s / A[j][j] */
        movsd   (%r9,%r13,8), %xmm1 /* A[j][j] */
        divsd   %xmm1, %xmm0
        movsd   %xmm0, (%r8,%r13,8) /* store A[i][j] */
        jmp     .Lcol_next

.Ldiag:
        /* require s > 0 (also rejects NaN: unordered compares set CF=1) */
        pxor    %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lfail
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r8,%r13,8) /* store A[i][i] = sqrt(s) */

.Lcol_next:
        inc     %r13
        cmp     %r12, %r13
        jle     .Lcol_loop          /* j <= i */

        inc     %r12
        cmp     %rdi, %r12
        jl      .Lrow_loop          /* i < n */

        /* success: return 0 */
        xor     %eax, %eax
        jmp     .Lret

.Lfail:
        /* return i + 1 (1-based index of the failed leading submatrix) */
        lea     1(%r12), %rax

.Lret:
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   cholesky, . - cholesky
