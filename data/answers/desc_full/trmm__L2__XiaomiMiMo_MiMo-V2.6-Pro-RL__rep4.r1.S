/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64 ABI:
 *      %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
 *      (integer/pointer args and xmm args advance through separate register
 *       sequences, so the two pointers land in %rdx and %rcx, not %rcx/%r8)
 *
 * Computes      B := alpha * A^T * B
 * with A an m x m unit lower triangular matrix (row major, only the strictly
 * lower part used: element (k,i) is at A[k*m+i], k > i) and B an m x n row
 * major matrix that is overwritten in place.  A and B do not overlap.
 *
 *   (A^T B)[i][j] = sum_k A[k][i]*B[k][j]
 *                 = B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j]
 *
 * Rows are processed with increasing i: when row i is computed, rows k > i of
 * B are still the untouched originals, so the update is safe in place.  For a
 * fixed i the accumulations run with increasing k, i.e. exactly the rounding
 * of the obvious triple loop with a separate multiply and add (no FMA is
 * used).  alpha is applied to a row when it is complete.  The j loop is
 * vectorised with AVX2 (8 / 4 / 1 doubles per step); j is split into blocks of
 * 64 columns so that the touched parts of the rows of B stay cache resident.
 *
 * Register map inside the loops:
 *      r13 = A base, r14 = 8*n (B row stride), r15 = 8*m (A row stride)
 *      rdi = &B[0][n] (end of a row, fixed)
 *      r12 = &B[0][jb]   (current column block, also loop variable)
 *      r9  = &B[m][jb]   (block end of rows)
 *      rbx = 8*len       (bytes of the current column block)
 *      rsi = len         (columns of the current block)
 *      rbp = 8*(n-len)   (skip from the end of a block to the next row)
 *      rax = &B[i][jb], rdx = &A[i][i], rcx = &A[k][i]
 *      r8  = dst cursor, r11 = src cursor (column j), r10 = column counter
 *      ymm1 = alpha, ymm3 = A[k][i], xmm0 = alpha (scalar)
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r13              /* r13 = A                     */
        movq    %rcx, %r12              /* r12 = B                     */

        testq   %rdi, %rdi
        jle     .Lend
        testq   %rsi, %rsi
        jle     .Lend

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = alpha                */

        leaq    (,%rsi,8), %r14         /* r14 = 8*n  (B row stride)   */
        leaq    (,%rdi,8), %r15         /* r15 = 8*m  (A row stride)   */

        imulq   %r14, %rdi, %r9         /* r9  = m*8n                  */
        addq    %r12, %r9               /* r9  = &B[m][0]              */
        leaq    (%r12,%r14), %rdi       /* rdi = &B[0][n] (row end)    */

/* ---------------- column blocks (64 columns) -------------------- */
.Lcol:
        movq    %rdi, %rbx
        subq    %r12, %rbx              /* rbx = bytes of row left     */
        cmpq    $512, %rbx
        jle     .Llen
        movq    $512, %rbx              /* one block = 64 columns      */
.Llen:
        movq    %rbx, %rsi
        shrq    $3, %rsi                /* rsi = len (columns)         */
        movq    %r14, %rbp
        subq    %rbx, %rbp              /* rbp = 8*(n-len) (skip)      */

        movq    %r12, %rax              /* rax = &B[0][jb]             */
        movq    %r13, %rdx              /* rdx = &A[0][0]              */

/* ---------------- rows i = 0 .. m-1 ----------------------------- */
.Lrow:
        leaq    (%rdx,%r15), %rcx       /* rcx = &A[i+1][i]  (k start) */
        leaq    (%rax,%r14), %r11       /* r11 = &B[i+1][jb]           */
        cmpq    %r9, %r11
        jae     .Lscale                 /* last row: no k rows         */

/* ---------------- k = i+1 .. m-1  (axpy B[i] += a * B[k]) ------- */
.Lk:
        vmovsd  (%rcx), %xmm2
        vbroadcastsd %xmm2, %ymm3       /* ymm3 = a = A[k][i]          */
        movq    %rax, %r8               /* dst cursor                  */
        movq    %rsi, %r10              /* column counter = len        */
        cmpq    $8, %r10
        jl      .Lax4
.Lax8:
        vmovupd (%r8), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        vmovupd 32(%r8), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 32(%r8)
        addq    $64, %r8
        addq    $64, %r11
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Lax8
.Lax4:
        cmpq    $4, %r10
        jl      .LaxTail
        vmovupd (%r8), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %r8
        addq    $32, %r11
        subq    $4, %r10
.LaxTail:
        testq   %r10, %r10
        jle     .LaxDone
.Lax1:
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r8), %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)
        addq    $8, %r8
        addq    $8, %r11
        decq    %r10
        jg      .Lax1
.LaxDone:
        addq    %rbp, %r11              /* next row's block start      */
        addq    %r15, %rcx              /* next k in column i of A     */
        cmpq    %r9, %r11
        jb      .Lk

/* ---------------- scale row i by alpha -------------------------- */
.Lscale:
        movq    %rax, %r8
        movq    %rsi, %r10
        cmpq    $8, %r10
        jl      .Lsc4
.Lsc8:
        vmovupd (%r8), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        vmovupd 32(%r8), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, 32(%r8)
        addq    $64, %r8
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Lsc8
.Lsc4:
        cmpq    $4, %r10
        jl      .LscTail
        vmovupd (%r8), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %r8
        subq    $4, %r10
.LscTail:
        testq   %r10, %r10
        jle     .LscDone
.Lsc1:
        vmovsd  (%r8), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8)
        addq    $8, %r8
        decq    %r10
        jg      .Lsc1
.LscDone:
        addq    %r14, %rax              /* next row of B               */
        leaq    8(%rdx,%r15), %rdx      /* &A[i+1][i+1]                */
        cmpq    %r9, %rax
        jb      .Lrow

/* ---------------- next column block ----------------------------- */
        addq    %rbx, %r12              /* &B[0][jb+len]               */
        addq    %rbx, %r9               /* &B[m][jb+len]               */
        cmpq    %rdi, %r12
        jb      .Lcol

.Lend:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
