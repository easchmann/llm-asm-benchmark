/* long cholesky(long n, double *A)
 *   rdi = n, rsi = A (row-major). Lower triangle is read and overwritten with L.
 *
 * Row-oriented (Cholesky-Banachiewicz) in-place algorithm:
 *   for i = 0..n-1:
 *     for j = 0..i:
 *       s = A[i][j] - sum_{k<j} L[i][k]*L[j][k]
 *       if i == j: if !(s > 0) return i+1;  L[i][i] = sqrt(s)
 *       else:      L[i][j] = s / L[j][j]
 *   return 0
 *
 * Register use: r8 = i, r9 = j, r10 = k, r11 = i*n, rdx = j*n,
 * rax = scratch index, xmm0 = s, xmm1/xmm2 = temporaries.
 * Only caller-saved registers are touched, so no prologue/epilogue is needed.
 */

    .text
    .globl cholesky
    .type  cholesky, @function

cholesky:
    xorl    %r8d, %r8d              /* i = 0 */

.Li:
    cmpq    %rdi, %r8               /* if i >= n: done */
    jge     .Ldone
    movq    %r8, %r11
    imulq   %rdi, %r11              /* r11 = i*n */
    xorl    %r9d, %r9d              /* j = 0 */

.Lj:
    movq    %r9, %rdx
    imulq   %rdi, %rdx              /* rdx = j*n */
    leaq    (%r11,%r9), %rax        /* index i*n + j */
    movsd   (%rsi,%rax,8), %xmm0    /* s = A[i][j] */
    xorl    %r10d, %r10d            /* k = 0 */

.Lk:
    cmpq    %r9, %r10               /* while k < j */
    jge     .Lkdone
    leaq    (%r11,%r10), %rax       /* L[i][k] */
    movsd   (%rsi,%rax,8), %xmm1
    leaq    (%rdx,%r10), %rax       /* L[j][k] */
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0            /* s -= L[i][k]*L[j][k] */
    incq    %r10
    jmp     .Lk

.Lkdone:
    cmpq    %r8, %r9                /* j == i ? */
    je      .Ldiag

    /* Off-diagonal: L[i][j] = s / L[j][j] */
    leaq    (%rdx,%r9), %rax
    movsd   (%rsi,%rax,8), %xmm1    /* L[j][j] */
    divsd   %xmm1, %xmm0
    leaq    (%r11,%r9), %rax
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %r9
    jmp     .Lj

.Ldiag:
    /* Diagonal: require s > 0 (false for NaN too), then L[i][i] = sqrt(s) */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            /* compare s with 0 */
    jbe     .Lfail                  /* s <= 0 or unordered */
    sqrtsd  %xmm0, %xmm0
    leaq    (%r11,%r9), %rax
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %r8                     /* next row */
    jmp     .Li

.Lfail:
    leaq    1(%r8), %rax            /* return i + 1 */
    ret

.Ldone:
    xorl    %eax, %eax              /* return 0 */
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
