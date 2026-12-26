/* long cholesky(long n, double *A)
 *
 * Left-looking Cholesky factorization (lower triangle), AVX-vectorized
 * inner dot products.  Only entries A[i*n+j] with i >= j are read or
 * written.
 *
 *   step k:  L[k][j] = (A[k][j] - sum_{l<j} L[k][l]*L[j][l]) / L[j][j]
 *            for j < k
 *            piv     = A[k][k] - sum_{l<k} L[k][l]^2
 *            when piv <= 0 (or NaN), return k+1, meaning the leading
 *            (k+1)x(k+1) submatrix is not positive definite; k is the
 *            smallest index with that property.
 *            otherwise L[k][k] = sqrt(piv).
 *
 * Arguments:  rdi = n (long),  rsi = A (double *)
 * Returns:    rax = 0 on success, else k+1.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

/* -----------------------------------------------------------------------
 * DOT macro: 4-wide (AVX) double dot product.
 *   in :  r8 = ptr a, r9 = ptr b, rcx = element count
 *   out:  xmm0 (low double) = sum_{i=0}^{count-1} a[i]*b[i]
 *   clobbers: rax, rcx, r8, r9, xmm1, xmm2, ymm0
 * --------------------------------------------------------------------- */
.macro DOT
        vxorpd  %ymm0, %ymm0, %ymm0      /* vector accumulator           */
        vxorpd  %xmm1, %xmm1, %xmm1      /* scalar remainder accumulator */
        movq    %rcx, %rax
        shrq    $2, %rax                 /* number of 4-element blocks   */
        je      2f
1:
        vmovupd (%r8), %ymm2
        vmulpd  (%r9), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jne     1b
2:
        andq    $3, %rcx                 /* remaining 0..3 elements      */
        je      4f
3:
        vmovsd  (%r8), %xmm2
        vmulsd  (%r9), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $8, %r8
        addq    $8, %r9
        decq    %rcx
        jne     3b
4:                                       /* horizontal sum ymm0 -> xmm0  */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0      /* add remainder part           */
.endm

cholesky:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = n                      */
        movq    %rsi, %r14              /* r14 = A                      */
        xorl    %r12d, %r12d            /* r12 = k = 0                  */

.Lk_loop:
        cmpq    %r15, %r12
        jge     .Lsuccess               /* all n pivots positive: done  */

        movq    %r12, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %rbx     /* rbx = rowK = &A[k*n]         */

        xorl    %r13d, %r13d            /* r13 = j = 0                  */
.Lj_loop:
        cmpq    %r12, %r13
        jge     .Lpivot                 /* j == k: handle diagonal      */

        movq    %r13, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %rbp     /* rbp = rowJ = &A[j*n]         */

        vmovsd  (%rbx,%r13,8), %xmm3    /* s = A[k*n+j]                 */
        movq    %rbx, %r8
        movq    %rbp, %r9
        movq    %r13, %rcx
        DOT                             /* xmm0 = sum L[k][l]*L[j][l]   */
        vsubsd  %xmm0, %xmm3, %xmm3
        vdivsd  (%rbp,%r13,8), %xmm3, %xmm3   /* s /= L[j][j]           */
        vmovsd  %xmm3, (%rbx,%r13,8)    /* L[k][j] = s                  */

        incq    %r13
        jmp     .Lj_loop

.Lpivot:
        vmovsd  (%rbx,%r12,8), %xmm3    /* piv = A[k*n+k]               */
        movq    %rbx, %r8
        movq    %rbx, %r9
        movq    %r12, %rcx
        DOT                             /* xmm0 = sum L[k][l]^2         */
        vsubsd  %xmm0, %xmm3, %xmm3

        vxorpd  %xmm4, %xmm4, %xmm4
        vucomisd %xmm4, %xmm3           /* CF or ZF set when piv <= 0   */
        jbe     .Lfail                  /* (also catches NaN)           */

        vsqrtsd %xmm3, %xmm3, %xmm3
        vmovsd  %xmm3, (%rbx,%r12,8)    /* L[k][k] = sqrt(piv)          */

        incq    %r12
        jmp     .Lk_loop

.Lfail:
        leaq    1(%r12), %rax           /* return k+1                   */
        jmp     .Ldone

.Lsuccess:
        xorl    %eax, %eax              /* return 0                     */

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
