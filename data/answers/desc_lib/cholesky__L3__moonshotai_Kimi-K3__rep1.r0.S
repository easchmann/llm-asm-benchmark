/* cholesky.S
 *
 * long cholesky(long n, double *A)
 *
 * Cholesky factorisation of a symmetric positive definite matrix.
 * Only the lower triangle of A is read; the lower triangle (including
 * the diagonal) is overwritten with L such that A = L * L^T.
 * Returns 0 on success, or k+1 if the top-left (k+1)x(k+1) block is
 * the smallest leading block that is not positive definite.
 *
 * System V calling convention:
 *   rdi = n, rsi = A
 *
 * Register usage:
 *   r14 = n, r15 = A
 *   rbx = j (outer column index)
 *   r12 = i (row index in column update)
 *   r13 = k (dot-product index)
 *   r8  = &A[j*n]      (row j base)
 *   rcx = &A[i*n]      (row i base)
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              /* r14 = n */
    mov     %rsi, %r15              /* r15 = A */

    xor     %ebx, %ebx              /* j = 0 */

.Louter_j:
    cmp     %r14, %rbx
    jge     .Lsuccess               /* j >= n -> done */

    /* row j base: r8 = A + 8*(j*n) */
    mov     %r14, %rax
    imul    %rbx, %rax              /* rax = j*n */
    lea     (%r15,%rax,8), %r8

    /* s = A[j*n + j] */
    movsd   (%r8,%rbx,8), %xmm0

    /* s -= sum_{k<j} L[j,k]^2 */
    xor     %r13d, %r13d            /* k = 0 */
.Ldiag_k:
    cmp     %rbx, %r13
    jge     .Ldiag_done
    movsd   (%r8,%r13,8), %xmm1     /* L[j,k] */
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %r13
    jmp     .Ldiag_k
.Ldiag_done:

    /* require s > 0 (also rejects NaN) */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0            /* compare s with 0.0 */
    jbe     .Lfail                  /* s <= 0 or unordered */

    /* L[j,j] = sqrt(s) */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r8,%rbx,8)

    /* for i = j+1 .. n-1:
         t = A[i*n+j] - sum_{k<j} L[i,k]*L[j,k];
         L[i,j] = t / L[j,j];                                  */
    lea     1(%rbx), %r12           /* i = j + 1 */
.Lcol_i:
    cmp     %r14, %r12
    jge     .Lnext_j

    /* row i base: rcx = A + 8*(i*n) */
    mov     %r14, %rax
    imul    %r12, %rax
    lea     (%r15,%rax,8), %rcx

    movsd   (%rcx,%rbx,8), %xmm0    /* t = A[i*n + j] */

    xor     %r13d, %r13d            /* k = 0 */
.Lcol_k:
    cmp     %rbx, %r13
    jge     .Lcol_k_done
    movsd   (%rcx,%r13,8), %xmm1    /* L[i,k] */
    mulsd   (%r8,%r13,8), %xmm1     /* * L[j,k] */
    subsd   %xmm1, %xmm0
    inc     %r13
    jmp     .Lcol_k
.Lcol_k_done:

    divsd   (%r8,%rbx,8), %xmm0     /* t / L[j,j] */
    movsd   %xmm0, (%rcx,%rbx,8)    /* L[i,j] = ... */

    inc     %r12
    jmp     .Lcol_i

.Lnext_j:
    inc     %rbx
    jmp     .Louter_j

.Lfail:
    lea     1(%rbx), %rax           /* return j + 1 */
    jmp     .Lout

.Lsuccess:
    xor     %eax, %eax              /* return 0 */

.Lout:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
