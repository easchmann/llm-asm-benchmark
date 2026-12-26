/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * (A^T * B)
 *
 * Memory layout:
 *   A is m x m, row-major, unit lower triangular.  The diagonal is taken to be
 *   1; only entries A[k][i] with k > i are read, all other entries of A are
 *   ignored.
 *   B is m x n, row-major and is overwritten in place with the result.
 *
 * Algorithm (row i of the result):
 *   row_i := alpha * ( row_i(B) + sum_{k=i+1..m-1} A[k][i] * row_k(B) )
 * Rows are processed with increasing i, so every row k > i is still untouched
 * when row i is updated, which makes the in-place update safe.
 *
 * System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Register use:
 *   rdi  m                       rsi  n
 *   rdx  A base                  rcx  B base
 *   ymm0 alpha broadcast         ymm2 A[k][i] broadcast
 *   r8   &B[i][0]                r10  &B[k][0]
 *   rax  &A[k][i]                r9   i     r11 = k
 *   rbx  j (column)              r12  n & ~3
 *   rbx, r12 are callee saved and are preserved.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd %xmm0, %ymm0        /* ymm0 = alpha in all lanes */

        movq    %rsi, %r12
        andq    $-4, %r12                /* r12 = n & ~3 : vector part size */

        movq    %rcx, %r8                /* r8 = &B[i][0], i = 0 */
        leaq    (%rdx,%rdi,8), %rax      /* rax = &A[i+1][i] = A + 8*m */
        xorl    %r9d, %r9d               /* r9  = i */

        /* ------------- row loop: i = 0 .. m-1 ------------- */
.Li:
        cmpq    %rdi, %r9
        jge     .Ldone

        leaq    1(%r9), %r11             /* r11 = k = i+1 */
        leaq    (%r8,%rsi,8), %r10       /* r10 = &B[i+1][0] */
        cmpq    %rdi, %r11
        jge     .Lscale                  /* no rows below the diagonal */

        /* ------- column-accumulation loop: k = i+1 .. m-1 ------- */
.Lk:
        vbroadcastsd (%rax), %ymm2       /* ymm2 = A[k][i] broadcast */

        xorl    %ebx, %ebx               /* j = 0 */

        /* vector part, 4 doubles per step */
.Lkv:
        cmpq    %r12, %rbx
        jge     .Lks
        vmovupd (%r8,%rbx,8),  %ymm3     /* B[i][j..j+3] */
        vmovupd (%r10,%rbx,8), %ymm4     /* B[k][j..j+3] */
        vmulpd  %ymm4, %ymm2, %ymm4      /* A[k][i] * B[k][..] */
        vaddpd  %ymm3, %ymm4, %ymm3      /* + B[i][..] */
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lkv

        /* scalar tail */
.Lks:
        cmpq    %rsi, %rbx
        jge     .Lknext
        vmovsd  (%r8,%rbx,8),  %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lks

.Lknext:
        incq    %r11
        cmpq    %rdi, %r11
        jge     .Lscale
        leaq    (%r10,%rsi,8), %r10      /* r10 -> &B[k+1][0], step 8*n */
        leaq    (%rax,%rdi,8), %rax      /* rax -> &A[k+1][i], step 8*m */
        jmp     .Lk

        /* ------------- scale row i by alpha ------------- */
.Lscale:
        xorl    %ebx, %ebx               /* j = 0 */

.Lsv:                                   /* vector part */
        cmpq    %r12, %rbx
        jge     .Lss
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3      /* alpha * B[i][..] */
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        jmp     .Lsv

.Lss:                                   /* scalar tail */
        cmpq    %rsi, %rbx
        jge     .Lnextrow
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        jmp     .Lss

        /* ------------- advance to the next row ------------- */
.Lnextrow:
        incq    %r9
        leaq    (%r8,%rsi,8), %r8        /* r8 -> &B[i+1][0] */
        leaq    8(%rax,%rdi,8), %rax     /* rax -> &A[i+2][i+1], step 8*(m+1) */
        jmp     .Li

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
