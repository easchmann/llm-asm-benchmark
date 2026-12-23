/*
 * trmm -- unit lower triangular matrix-matrix multiply
 *
 *   void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Computed (row major layout):
 *
 *   for i = 0 .. m-1
 *       for j = 0 .. n-1
 *           B[i][j] = alpha * ( B[i][j]
 *                               + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * A is unit lower triangular: only A[k][i] with k > i is read; the
 * diagonal is implicitly 1 and the entries above the diagonal are
 * ignored.  While row i of B is computed, only row i of B is written,
 * so the rows k > i that feed the update are still untouched -- the
 * update is done in place and rows are visited in increasing order.
 *
 * Register usage:
 *   rdi = m                       (kept for the whole function)
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *   r8  = &B[i][0]
 *   r9  = i
 *   r10 = &B[k][0]
 *   r11 = k
 *   rax = &A[k][i]
 *   rbx = j
 *   r12 = 4*(n/4) : length of the fully vectorized part
 *   ymm0 = alpha broadcast  (xmm0 lane 0 still holds alpha)
 *   ymm2 = A[k][i] broadcast
 *   ymm3, ymm4 / xmm3, xmm4 = temporaries
 *
 * The loops advance by 8*n bytes per row of B and by 8*m bytes per row
 * of A, so no multiply is needed inside the loops (only one imul per
 * outer iteration to find the first A[k][i] of the row).
 *
 * Every vector loop is entered only after an explicit bounds test
 * (r12 may be 0 when n < 4), so no store is ever performed past the
 * last row element.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12

        /* ymm0 = alpha, alpha, alpha, alpha */
        vbroadcastsd %xmm0, %ymm0

        /* r12 = vector length: 4 * (n / 4) */
        movq    %rsi, %r12
        andq    $-4, %r12

        movq    %rcx, %r8               /* r8 = &B[0][0] */
        xorq    %r9, %r9                /* i = 0 */

.L_row:
        /* ---- B[i] += sum_{k>i} A[k][i] * B[k] ---- */
        leaq    1(%r9), %r11            /* k = i + 1 */
        cmpq    %rdi, %r11
        jae     .L_scale                /* i == m-1: no rows below */

        /* rax = &A[i+1][i] = A + 8*((i+1)*m + i) */
        leaq    1(%r9), %rax
        imulq   %rdi, %rax
        addq    %r9, %rax
        leaq    (%rdx,%rax,8), %rax

        leaq    (%r8,%rsi,8), %r10      /* r10 = &B[i+1][0] = &B[k][0] */

.L_k:
        /* ymm2 = A[k][i] broadcast */
        vbroadcastsd (%rax), %ymm2

        /* vector part: j = 0 .. r12-1, 4 doubles at a time */
        xorq    %rbx, %rbx
        cmpq    %r12, %rbx              /* skip entirely when n < 4 */
        jae     .L_acc_tail
.L_acc_vec:
        vmovupd (%r8,%rbx,8),  %ymm3
        vmovupd (%r10,%rbx,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4     /* A[k][i] * B[k][j..] */
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_acc_vec

        /* scalar tail: j = r12 .. n-1 */
.L_acc_tail:
        cmpq    %rsi, %rbx
        jae     .L_acc_done
.L_acc_scalar:
        vmovsd  (%r8,%rbx,8),  %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        cmpq    %rsi, %rbx
        jb      .L_acc_scalar

.L_acc_done:
        addq    $1, %r11                /* k++ */
        leaq    (%r10,%rsi,8), %r10     /* &B[k+1][0] */
        leaq    (%rax,%rdi,8), %rax     /* &A[k+1][i] */
        cmpq    %rdi, %r11
        jb      .L_k

        /* ---- B[i] *= alpha ---- */
.L_scale:
        xorq    %rbx, %rbx
        cmpq    %r12, %rbx              /* skip entirely when n < 4 */
        jae     .L_scale_tail
.L_scale_vec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_scale_vec

.L_scale_tail:
        cmpq    %rsi, %rbx
        jae     .L_scale_done
.L_scale_scalar:
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        addq    $1, %rbx
        cmpq    %rsi, %rbx
        jb      .L_scale_scalar

.L_scale_done:
        leaq    (%r8,%rsi,8), %r8       /* &B[i+1][0] */
        addq    $1, %r9                 /* i++ */
        cmpq    %rdi, %r9
        jb      .L_row

        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
