/* cholesky.S — Cholesky decomposition, in-place, row-major double matrix.
 * long cholesky(long n, double *A)   (System V AMD64 ABI: n in %rdi, A in %rsi)
 *
 * Scalar SSE2 implementation that follows the reference C loop order
 * exactly (same accumulation order, same rounding), for the passed-in
 * n and A on Linux x86-64, GNU/AT&T syntax.
 */

    .text
    .globl  cholesky
    .p2align 4
cholesky:
    /* save callee-saved registers (no calls are made, so stack
       alignment per the ABI does not need to be maintained here) */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12          /* r12 = n                       */
    movq    %rsi, %r13          /* r13 = A                       */
    movq    %r12, %r9
    shlq    $3, %r9             /* r9  = n * 8  (row stride)     */
    xorl    %ebp, %ebp          /* j = 0                         */
    movq    %r13, %r15          /* r15 = rowJ = A + j*n          */

/* ------------------------------------------------------------------ */
.Louter:
    /* d = A[j*n + j] */
    movsd   (%r15,%rbp,8), %xmm0

    /* d -= A[j*n+k]^2  for k = 0 .. j-1 */
    xorl    %ebx, %ebx          /* k = 0 */
.Ldsum:
    cmpq    %rbp, %rbx
    jge     .Ldsum_done
    movsd   (%r15,%rbx,8), %xmm1   /* A[j*n + k] */
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rbx
    jmp     .Ldsum
.Ldsum_done:

    /* if (!(d > 0.0)) return j + 1;   (comisd treats NaN as unordered,
       so NaN also fails the "above" test, matching !(d>0.0)) */
    xorps   %xmm2, %xmm2
    comisd  %xmm2, %xmm0        /* compare d with 0.0 */
    ja      .Lpositive
    movq    %rbp, %rax
    incq    %rax
    jmp     .Lepi
.Lpositive:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbp,8)   /* A[j*n + j] = sqrt(d) */
    movapd  %xmm0, %xmm4           /* xmm4 = d */

    /* inner loop over rows i = j+1 .. n-1 */
    leaq    (%r15,%r9), %r14    /* r14 = rowI = A + (j+1)*n */
    movq    %rbp, %r10
    incq    %r10                /* i = j + 1 */
.Liloop:
    cmpq    %r12, %r10
    jge     .Linext

    /* s = A[i*n + j] */
    movsd   (%r14,%rbp,8), %xmm1

    /* s -= A[i*n+k] * A[j*n+k]  for k = 0 .. j-1 */
    xorl    %ebx, %ebx
.Lsk:
    cmpq    %rbp, %rbx
    jge     .Lsk_done
    movsd   (%r14,%rbx,8), %xmm2      /* A[i*n + k] */
    mulsd   (%r15,%rbx,8), %xmm2      /* * A[j*n + k] */
    subsd   %xmm2, %xmm1
    incq    %rbx
    jmp     .Lsk
.Lsk_done:

    /* A[i*n + j] = s / d */
    divsd   %xmm4, %xmm1
    movsd   %xmm1, (%r14,%rbp,8)

    addq    %r9, %r14           /* rowI += n */
    incq    %r10
    jmp     .Liloop
.Linext:

    /* next column j */
    addq    %r9, %r15           /* rowJ += n */
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Louter

    /* return 0 */
    xorl    %eax, %eax
.Lepi:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .type   cholesky, @function
    .size   cholesky, .-cholesky
