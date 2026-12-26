/* cholesky.S — Cholesky decomposition, row-major n x n double matrix.
 * long cholesky(long n, double *A)
 * System V AMD64: rdi = n, rsi = A. Returns 0 on success, or j+1 on failure.
 */

    .text
    .globl cholesky
    .type cholesky, @function

/* Register usage:
 *   rdi = n             (kept)
 *   rsi = A             (kept)
 *   r8  = j             (outer column index)
 *   r9  = k             (inner loop index)
 *   r10 = j*n           (row offset of row j)
 *   rax, rcx, rdx       scratch
 *   xmm0 = d / s accumulator
 *   xmm1 = product term
 *   xmm4 = 0.0
 *   xmm5 = d (the diagonal sqrt value)
 */
cholesky:
    xorl    %r8d, %r8d              /* j = 0 */
    xorl    %r10d, %r10d            /* j*n = 0 */

.Ljloop:
    /* d = A[j*n + j] */
    mov     %r10, %rax
    add     %r8, %rax               /* rax = j*n + j */
    movsd   (%rsi,%rax,8), %xmm0

    /* for k in 0..j-1: d -= A[j*n+k]^2 */
    test    %r8, %r8
    jz      .Lkdone
    xorl    %r9d, %r9d              /* k = 0 */
.Lkloop:
    mov     %r10, %rax
    add     %r9, %rax               /* rax = j*n + k */
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1            /* A[j*n+k] * A[j*n+k] */
    subsd   %xmm1, %xmm0
    inc     %r9
    cmp     %r8, %r9
    jl      .Lkloop
.Lkdone:
    /* if (!(d > 0.0)) return j + 1;  (this also catches NaN) */
    xorps   %xmm4, %xmm4
    comisd  %xmm4, %xmm0            /* compare d with 0.0 */
    ja      .Lpos                   /* d > 0.0 (unordered -> CF=ZF=PF=1, not taken) */
    lea     1(%r8), %rax
    ret

.Lpos:
    /* d = sqrt(d); A[j*n + j] = d; */
    sqrtsd  %xmm0, %xmm0
    mov     %r10, %rax
    add     %r8, %rax               /* rax = j*n + j */
    movsd   %xmm0, (%rsi,%rax,8)
    movapd  %xmm0, %xmm5            /* xmm5 = d */

    /* for (i = j+1; i < n; i++) { ... } */
    lea     1(%r8), %rcx            /* i = j + 1 */
    cmp     %rdi, %rcx
    jge     .Lnextj

.Liloop:
    /* rdx = i*n */
    mov     %rcx, %rax
    imul    %rdi, %rax
    mov     %rax, %rdx

    /* s = A[i*n + j] */
    mov     %r8, %rax
    add     %rdx, %rax              /* rax = i*n + j */
    movsd   (%rsi,%rax,8), %xmm0

    /* for k in 0..j-1: s -= A[i*n+k] * A[j*n+k] */
    xorl    %r9d, %r9d              /* k = 0 */
    jmp     .Liktest
.Likloop:
    mov     %r9, %rax
    add     %rdx, %rax              /* rax = i*n + k */
    movsd   (%rsi,%rax,8), %xmm1    /* A[i*n+k] */
    mov     %r9, %rax
    add     %r10, %rax              /* rax = j*n + k */
    mulsd   (%rsi,%rax,8), %xmm1    /* * A[j*n+k] */
    subsd   %xmm1, %xmm0
    inc     %r9
.Liktest:
    cmp     %r8, %r9
    jl      .Likloop

.Likdone:
    /* A[i*n + j] = s / d */
    divsd   %xmm5, %xmm0
    mov     %r8, %rax
    add     %rdx, %rax              /* rax = i*n + j */
    movsd   %xmm0, (%rsi,%rax,8)

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Liloop

.Lnextj:
    /* j++; j*n += n; loop while j < n */
    add     %rdi, %r10
    inc     %r8
    cmp     %rdi, %r8
    jl      .Ljloop

    xorl    %eax, %eax              /* return 0 */
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
