/* long cholesky(long n, double *A)
 *
 * System V AMD64 ABI:
 *   n  in %rdi
 *   A  in %rsi   (row-major n x n matrix, in/out)
 *   return value in %rax  (0 on success, j+1 on failure)
 *
 * In-place Cholesky factorization of the lower triangle.
 * Uses only SSE2 scalar instructions and calls no other functions.
 * The floating-point operation order matches the C source exactly.
 */
    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorl    %ebx, %ebx              /* j = 0 */
    testq   %rdi, %rdi
    jle     .Lret_zero              /* if (n <= 0) return 0 */

.Lj_loop:
    /* r14 = &A[j*n] */
    movq    %rbx, %r14
    imulq   %rdi, %r14              /* r14 = j*n */
    leaq    (%rsi,%r14,8), %r14

    /* d = A[j*n+j] */
    movsd   (%r14,%rbx,8), %xmm0

    /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k] */
    xorl    %r13d, %r13d            /* k = 0 */
.Ld_k:
    cmpq    %rbx, %r13
    jge     .Ld_done                /* k >= j -> done */
    movsd   (%r14,%r13,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addq    $1, %r13
    jmp     .Ld_k
.Ld_done:

    /* if (!(d > 0.0)) return j+1; */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            /* compare d with 0.0 */
    jbe     .Lfail                  /* d <= 0 or NaN -> failure */

    /* d = sqrt(d); A[j*n+j] = d; */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rbx,8)

    /* for (i = j+1; i < n; i++) */
    leaq    1(%rbx), %r12           /* i = j+1 */
    cmpq    %rdi, %r12
    jge     .Lj_next                /* i >= n -> skip */
.Li_loop:
    /* r10 = &A[i*n] */
    movq    %r12, %r10
    imulq   %rdi, %r10              /* r10 = i*n */
    leaq    (%rsi,%r10,8), %r10

    /* s = A[i*n+j] */
    movsd   (%r10,%rbx,8), %xmm2

    /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k] */
    xorl    %r13d, %r13d            /* k = 0 */
.Ls_k:
    cmpq    %rbx, %r13
    jge     .Ls_done                /* k >= j -> done */
    movsd   (%r10,%r13,8), %xmm1
    mulsd   (%r14,%r13,8), %xmm1
    subsd   %xmm1, %xmm2
    addq    $1, %r13
    jmp     .Ls_k
.Ls_done:

    /* A[i*n+j] = s / d */
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10,%rbx,8)

    addq    $1, %r12
    cmpq    %rdi, %r12
    jl      .Li_loop                /* i < n -> continue */

.Lj_next:
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lj_loop                /* j < n -> continue */

.Lret_zero:
    xorl    %eax, %eax              /* return 0 */
    jmp     .Lepilogue
.Lfail:
    leaq    1(%rbx), %rax           /* return j+1 */
.Lepilogue:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
