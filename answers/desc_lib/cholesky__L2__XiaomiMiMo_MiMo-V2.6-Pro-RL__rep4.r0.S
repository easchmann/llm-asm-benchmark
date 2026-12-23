/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation of the lower triangle of the n x n
 * symmetric positive definite matrix A (row-major storage, element (i,j)
 * lives at A[i*n + j]).
 *
 *   A = L * L^T,  L lower triangular with positive diagonal.
 *
 * On success the lower triangle of A is overwritten with L, the strict
 * upper triangle is left untouched and 0 is returned.  If the leading
 * (k+1) x (k+1) principal submatrix is the first one that is not
 * positive definite, k+1 is returned and A is left partly overwritten.
 *
 * Algorithm (row oriented form of the classic Cholesky factorisation):
 *
 *   for j = 0 .. n-1:
 *       d = A[j][j] - sum_{k<j} L[j][k]^2
 *       if !(d > 0) return j+1             (also catches NaN)
 *       L[j][j] = sqrt(d)
 *       for i = j+1 .. n-1:
 *           L[i][j] = (A[i][j] - sum_{k<j} L[i][k] * L[j][k]) / L[j][j]
 *
 * Inner products use AVX 4-way/8-way double vectorisation with two
 * accumulators and a scalar tail (summing in this order changes the
 * result only within a few ulps).
 *
 * Register usage:
 *   %rbx = A (base)      %r12 = n          %r13 = j
 *   %r14 = &A[j][0]      %r15 = &A[j][j]
 *   %r8  = 8*n           %r9  = 8*(n+1)
 *   %rsi = &A[i][0]      %rdi = &A[i][j]   %rdx = rows left
 *
 * System V ABI, no external calls, no AVX-512.
 */

/* DOTPROD res, pa, pb, cnt
 *   res <= sum_{t=0}^{cnt-1} pa[t] * pb[t]     (double)
 *   pa/cnt inputs are preserved; clobbers %rax, %r10, %r11,
 *   %ymm0/%ymm1/%ymm2/%ymm4/%ymm5/%ymm6, %xmm7.
 */
        .macro  DOTPROD  res, pa, pb, cnt
        movq    \pa, %r10
        movq    \pb, %r11
        movq    \cnt, %rax
        vxorpd  %ymm0, %ymm0, %ymm0          /* acc vector 0   */
        vxorpd  %ymm1, %ymm1, %ymm1          /* acc vector 1   */
        vxorpd  %xmm7, %xmm7, %xmm7          /* acc scalar tail */
        cmpq    $8, %rax
        jb      1f
0:      vmovupd (%r10), %ymm2                /* 8-element block  */
        vmovupd 32(%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmovupd 32(%r11), %ymm6
        vmulpd  %ymm5, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %rax
        cmpq    $8, %rax
        jae     0b
1:      cmpq    $4, %rax
        jb      2f
        vmovupd (%r10), %ymm2                /* 4-element block   */
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax
2:      testq   %rax, %rax
        jz      3f
4:      vmovsd  (%r10), %xmm2                /* scalar tail       */
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     4b
3:      vaddpd  %ymm1, %ymm0, %ymm0          /* horizontal sum    */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, \res
        .endm

        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12                    /* r12 = n            */
        movq    %rsi, %rbx                    /* rbx = A            */
        testq   %rdi, %rdi
        jle     .Lok                          /* n <= 0 -> return 0 */

        movq    %rdi, %r8
        salq    $3, %r8                       /* r8  = 8*n          */
        leaq    8(%r8), %r9                   /* r9  = 8*(n+1)      */

        xorq    %r13, %r13                    /* j = 0              */
        movq    %rbx, %r14                    /* &A[0][0]           */
        movq    %rbx, %r15                    /* &A[0][0] (diagonal)*/

        .p2align 4
.Lcol:
        /* ---- diagonal: d = A[j][j] - sum_{k<j} L[j][k]^2 ---- */
        DOTPROD %xmm1, %r14, %r14, %r13
        vmovsd  (%r15), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3           /* d                  */
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm3                  /* d ? 0.0            */
        jbe     .Lfail                        /* !(d > 0) -> j+1    */
        vsqrtsd %xmm3, %xmm3, %xmm3           /* L[j][j] = sqrt(d)  */
        vmovsd  %xmm3, (%r15)

        /* ---- rows i = j+1 .. n-1 ---- */
        movq    %r12, %rdx
        subq    %r13, %rdx
        decq    %rdx                          /* n - j - 1 rows     */
        je      .Lnext
        leaq    (%r14,%r8), %rsi              /* &A[j+1][0]         */
        leaq    (%r15,%r8), %rdi              /* &A[j+1][j]         */
.Lrow:
        DOTPROD %xmm1, %rsi, %r14, %r13       /* sum_{k<j} Li[k]*Lj[k] */
        vmovsd  (%rdi), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2           /* s                  */
        vdivsd  %xmm3, %xmm2, %xmm2           /* s / L[j][j]        */
        vmovsd  %xmm2, (%rdi)                 /* store L[i][j]      */
        addq    %r8, %rsi                     /* next row           */
        addq    %r8, %rdi
        decq    %rdx
        jne     .Lrow

.Lnext:
        incq    %r13
        addq    %r8, %r14                     /* &A[j+1][0]         */
        addq    %r9, %r15                     /* &A[j+1][j+1]       */
        cmpq    %r12, %r13
        jl      .Lcol

.Lok:
        xorl    %eax, %eax                    /* success: return 0  */
        jmp     .Lret

.Lfail:
        leal    1(%r13), %eax                 /* return k+1         */

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
