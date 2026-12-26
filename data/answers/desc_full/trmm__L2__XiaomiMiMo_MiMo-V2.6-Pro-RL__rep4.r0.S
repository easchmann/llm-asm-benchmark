/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * System V AMD64 ABI: rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
 *
 * Computes      B := alpha * A^T * B
 * with A unit lower triangular (strictly lower part stored, row major, m x m)
 * and B an m x n matrix, row major, overwritten in place.
 *
 *   (A^T B)[i][j] = sum_k A[k][i] * B[k][j]
 *                 = B[i][j] + sum_{k > i} A[k][i] * B[k][j]      (A[k][i]=0 for k<i,
 *                                                                  A[i][i] = 1)
 *
 * Rows are processed in increasing i so that the rows k > i are still the
 * original rows when row i is computed.  For a row i the update
 *     B[i] += A[k][i] * B[k]      (k = i+1 .. m-1)
 * is done with ascending k, i.e. exactly the accumulation order of the obvious
 * reference triple loop (no FMA is used, so rounding matches mul+add C code),
 * and the multiplication by alpha is applied after all the accumulations.
 *
 * The inner "axpy" over the columns of a row is vectorised with AVX2 (8 doubles
 * per iteration, 4 and 1 wide tails).  Columns are processed in blocks of 64 to
 * keep the used part of the rows of B cache friendly for large matrices; that
 * reordering touches each B[i][j] exactly once, so the result per element is
 * unchanged.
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

        movq    %rdi, %r14          /* r14 = m                     */
        movq    %rsi, %r15          /* r15 = n                     */
        movq    %rcx, %r13          /* r13 = A                     */
        movq    %r8,  %r12          /* r12 = B                     */

        vbroadcastsd %xmm0, %ymm4   /* ymm4 = alpha (broadcast)    */

        movq    %r15, %rbp
        shlq    $3, %rbp            /* rbp = row stride of B (n*8) */

        cmpq    $1, %r14
        jl      .Lend
        cmpq    $1, %r15
        jl      .Lend

        xorl    %ebx, %ebx          /* jb = start column of block  */

.Lcol:
        movq    %r15, %r11
        subq    %rbx, %r11          /* columns left                */
        movq    $64, %rdx
        cmpq    %rdx, %r11
        cmovg   %rdx, %r11          /* r11 = len = min(64, n-jb)   */

        leaq    (%r12,%rbx,8), %rax /* rax = &B[0][jb]             */
        movq    %r14, %r8
        imulq   %rbp, %r8
        addq    %rax, %r8           /* r8  = &B[m][jb]  (end)      */
        leaq    (%r13,%r14,8), %rdx /* rdx = &A[1][0]   (i = 0)    */

.Lrow:
        movq    %rdx, %rdi          /* rdi = A column ptr (k=i+1)  */
        movq    %rax, %rsi
        addq    %rbp, %rsi          /* rsi = &B[i+1][jb]           */
        cmpq    %r8, %rsi
        jae     .Lscale             /* i == m-1: no k rows         */

.Lk:
        vmovsd  (%rdi), %xmm3
        vbroadcastsd %xmm3, %ymm3   /* ymm3 = A[k][i]              */

        movq    %rax, %rcx          /* dst cursor = &B[i][jb]      */
        movq    %rsi, %r10          /* src cursor = &B[k][jb]      */
        movq    %r11, %r9           /* column count                */

        cmpq    $8, %r9
        jl      .Lax4
.Lax8:
        vmovupd (%rcx), %ymm5
        vmovupd (%r10), %ymm6
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)

        vmovupd 32(%rcx), %ymm5
        vmovupd 32(%r10), %ymm6
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, 32(%rcx)

        addq    $64, %rcx
        addq    $64, %r10
        subq    $8, %r9
        cmpq    $8, %r9
        jge     .Lax8
.Lax4:
        cmpq    $4, %r9
        jl      .LaxTail
        vmovupd (%rcx), %ymm5
        vmovupd (%r10), %ymm6
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)
        addq    $32, %rcx
        addq    $32, %r10
        subq    $4, %r9
.LaxTail:
        testq   %r9, %r9
        jle     .LaxDone
.LaxLoop:
        vmovsd  (%rcx), %xmm5
        vmovsd  (%r10), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx)
        addq    $8, %rcx
        addq    $8, %r10
        decq    %r9
        jg      .LaxLoop
.LaxDone:
        leaq    (%rdi,%r14,8), %rdi /* next row of column i of A   */
        addq    %rbp, %rsi          /* next row of B               */
        cmpq    %r8, %rsi
        jb      .Lk

.Lscale:
        movq    %rax, %rcx
        movq    %r11, %r9
        cmpq    $8, %r9
        jl      .Lsc4
.Lsc8:
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)
        vmovupd 32(%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, 32(%rcx)
        addq    $64, %rcx
        subq    $8, %r9
        cmpq    $8, %r9
        jge     .Lsc8
.Lsc4:
        cmpq    $4, %r9
        jl      .LscTail
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)
        addq    $32, %rcx
        subq    $4, %r9
.LscTail:
        testq   %r9, %r9
        jle     .LscDone
.LscLoop:
        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx)
        addq    $8, %rcx
        decq    %r9
        jg      .LscLoop
.LscDone:
        addq    %rbp, %rax          /* next row of B               */
        leaq    8(%rdx,%r14,8), %rdx /* A ptr for the next i       */
        cmpq    %r8, %rax
        jb      .Lrow

        addq    %r11, %rbx          /* next column block           */
        cmpq    %r15, %rbx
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
