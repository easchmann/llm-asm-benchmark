/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = tril(L) * x for an n x n row-major matrix L.
 * Only elements with j <= i are read; entries above the diagonal are ignored.
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 *
 * Register use:
 *   r8  = i (row index)
 *   r9  = row stride in bytes (n * 8)
 *   r10 = pointer to row i of L (L + i*n*8)
 *   rax = j (column index)
 *   xmm0 = running sum for y[i]
 *   xmm1 = temporary product
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    movq    %rdi, %r9
    shlq    $3, %r9                 /* r9 = n * sizeof(double) */
    movq    %rsi, %r10              /* r10 = current row of L */
    xorl    %r8d, %r8d              /* i = 0 */

.Lrow:
    xorpd   %xmm0, %xmm0            /* sum = 0.0 */
    xorl    %eax, %eax              /* j = 0 */

.Lcol:
    /* sum += L[i*n + j] * x[j]  (for j <= i; the first iteration always runs) */
    movsd   (%r10,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax                     /* j++ */
    cmpq    %r8, %rax
    jle     .Lcol                    /* continue while j <= i */

    movsd   %xmm0, (%rcx,%r8,8)     /* y[i] = sum */

    incq    %r8                      /* i++ */
    addq    %r9, %r10                /* advance to next row of L */
    cmpq    %rdi, %r8
    jl      .Lrow

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
