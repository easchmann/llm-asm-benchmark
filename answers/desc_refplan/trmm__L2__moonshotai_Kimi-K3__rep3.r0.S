/* trmm: B = alpha * A^T * B
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * A is m x m unit lower triangular (diagonal taken as 1, only the strictly
 * lower part A[k][i] with k > i is read), row-major.  B is m x n row-major,
 * input and output.
 *
 * Result row i = alpha * (B row i + sum_{k=i+1}^{m-1} A[k][i] * B row k).
 * Rows are processed in increasing i, so the rows k > i that are read have
 * not been overwritten yet and the update can be done in place.
 *
 * Register use:
 *   rbx  = column index j
 *   r12  = n & -4 (vector/scalar split)
 *   r9   = row index i
 *   r8   = &B[i][0]
 *   r11  = k
 *   r10  = &B[k][0]
 *   rax  = &A[k][i]
 *   ymm0 = alpha (broadcast; xmm0 low lane stays alpha)
 *   ymm2 = A[k][i] (broadcast), ymm3/ymm4 temporaries
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0        /* ymm0 = alpha in all lanes */
    movq    %rsi, %r12
    andq    $-4, %r12                /* r12 = n & -4 */

    xorl    %r9d, %r9d               /* i = 0 */
    movq    %rcx, %r8                /* r8 = &B[0][0] */

.Lrow:
    cmpq    %rdi, %r9
    jge     .Ldone                   /* while (i < m) */

    /* k = i + 1; skip accumulation if k >= m */
    lea     1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale

    /* r10 = &B[k][0] = B + 8*(k*n) */
    movq    %r11, %r10
    imulq   %rsi, %r10
    lea     (%rcx,%r10,8), %r10

    /* rax = &A[k][i] = A + 8*(k*m + i) */
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    lea     (%rdx,%rax,8), %rax

.Lk:
    vbroadcastsd (%rax), %ymm2       /* ymm2 = A[k][i] in all lanes */

    xorl    %ebx, %ebx               /* j = 0 */
.Lkvec:                              /* B[i][j] += A[k][i] * B[k][j], 4 at a time */
    cmpq    %r12, %rbx
    jge     .Lkscalar
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r8,%rbx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lkvec
.Lkscalar:                           /* scalar tail */
    cmpq    %rsi, %rbx
    jge     .Lknext
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r8,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    addq    $1, %rbx
    jmp     .Lkscalar
.Lknext:
    lea     (%rax,%rdi,8), %rax      /* &A[k][i] += m (elements) */
    lea     (%r10,%rsi,8), %r10      /* B row k++ */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lk                      /* while (k < m) */

.Lscale:                             /* B[i][j] *= alpha for all j */
    xorl    %ebx, %ebx
.Lsvec:
    cmpq    %r12, %rbx
    jge     .Lsscalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lsvec
.Lsscalar:
    cmpq    %rsi, %rbx
    jge     .Lrownext
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    addq    $1, %rbx
    jmp     .Lsscalar
.Lrownext:
    addq    $1, %r9                  /* i++ */
    lea     (%r8,%rsi,8), %r8        /* r8 = &B[i][0] */
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
