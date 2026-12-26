/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation  A = L L^T  of a symmetric matrix stored
 * row-major (element (i,j) is A[i*n + j]).  Only entries with i >= j are read;
 * on return A[i*n+j] = L[i][j] for i >= j and the entries with i < j are left
 * untouched.
 *
 * Return value: 0 on success.  If the leading (k+1)x(k+1) principal submatrix
 * is not positive definite for the smallest such k, k+1 is returned; the
 * matrix is then only partly overwritten (columns 0 .. k-1 hold the factors
 * computed so far, column k is left unchanged).
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
 * No other function is called.  AVX (VEX) floating point instructions used.
 *
 * Algorithm: left-looking column update.  Only column j is written when
 * processing pivot j, and every entry A[i*n+j] (i >= j) still holds its
 * original value at that time, so no auxiliary storage is needed.
 *
 *     s       = A[j][j] - sum_{p<j} L[j][p]^2
 *     L[j][j] = sqrt(s)                             (requires s > 0)
 *     L[i][j] = (A[i][j] - sum_{p<j} L[i][p]*L[j][p]) / L[j][j]    (i > j)
 *
 * Underscores of the algorithm: only data with index p <= min(i,j) < ... is
 * touched, i.e. only the lower triangle is ever read or written.
 */

/* -------------------------------------------------------------------------
 * DOT_KERNEL
 *
 * In :
 *   %r10 : pointer to the first  array of doubles (a)
 *   %r11 : pointer to the second array of doubles (b)
 *   %rdx : number of elements (may be zero)
 * Out:
 *   %xmm0[63:0] = sum_{p=0}^{rdx-1} a[p] * b[p]
 * Clobbered: %r10, %r11, %rdx, %ymm0..%ymm7, %xmm8
 *
 * IMPORTANT: %ymm0..%ymm7 are completely destroyed, therefore no live value
 * may be kept in %xmm0..%xmm7 across an invocation of this macro.  The pivot
 * L[j][j] is held in %xmm12, which this macro never touches.
 * ------------------------------------------------------------------------- */
        .macro  DOT_KERNEL
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vpxor   %xmm8, %xmm8, %xmm8

        cmpq    $16, %rdx
        jb      2f                      /* fewer than 16 elements */
1:      /* main loop: 16 elements/iteration, 4 independent accumulators */
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm5
        vmovupd 64(%r10), %ymm6
        vmovupd 96(%r10), %ymm7
        vmulpd  (%r11), %ymm4, %ymm4
        vmulpd  32(%r11), %ymm5, %ymm5
        vmulpd  64(%r11), %ymm6, %ymm6
        vmulpd  96(%r11), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        subq    $16, %rdx
        cmpq    $16, %rdx
        jae     1b
2:      /* 4 elements per iteration */
        cmpq    $4, %rdx
        jb      4f
3:      vmovupd (%r10), %ymm4
        vmulpd  (%r11), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     3b
4:      /* scalar tail: 0..3 elements */
        testq   %rdx, %rdx
        jz      5f
6:      vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     6b
5:      /* vertical and horizontal reduction of the partial sums */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0       /* xmm0[0] = sum of the 4 lanes   */
        vaddsd  %xmm8, %xmm0, %xmm0       /* plus scalar tail              */
        .endm

        .text
        .p2align        5
        .globl          cholesky
        .type           cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %eax, %eax
        testq   %rdi, %rdi
        jle     .Lret                       /* n <= 0: nothing to do */

        movq    %rdi, %r12                  /* r12 = n                       */
        movq    %rdi, %r9
        shlq    $3, %r9                     /* r9  = 8*n = row stride (byte) */
        movq    %rsi, %r13                  /* r13 = start of row j          */
        xorl    %r15d, %r15d                /* r15 = j = 0                   */

.Lcol:
        /* -----------------------------------------------------------------
         * diagonal pivot:  s = A[j][j] - sum_{p<j} L[j][p]^2
         * ----------------------------------------------------------------- */
        movq    %r13, %r10
        movq    %r13, %r11
        movq    %r15, %rdx                  /* length = j                    */
        DOT_KERNEL                          /* %xmm0 = sum L[j][p]^2         */

        leaq    (%r13,%r15,8), %rax         /* rax = &A[j*n + j]             */
        vmovsd  (%rax), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2         /* s = A[j][j] - dot             */

        vxorpd  %xmm11, %xmm11, %xmm11      /* 0.0                           */
        vcomisd %xmm11, %xmm2
        jbe     .Lfail                      /* s <= 0 or NaN: not positive   */

        vsqrtsd %xmm2, %xmm2, %xmm12        /* xmm12 = ljj = sqrt(s)         */
        vmovsd  %xmm12, (%rax)              /* store L[j][j]                 */

        /* -----------------------------------------------------------------
         * rows below the diagonal of this column:
         *   L[i][j] = (A[i][j] - sum_{p<j} L[i][p]*L[j][p]) / ljj
         * %xmm12 (ljj) survives DOT_KERNEL; j's row base stays in %r13.
         * ----------------------------------------------------------------- */
        leaq    (%r13,%r9), %r14            /* r14 = row j+1                 */
        movq    %r12, %rbx
        subq    %r15, %rbx
        decq    %rbx                        /* rbx = n - j - 1 rows          */
        testq   %rbx, %rbx
        jle     .Lnext

.Lrow:
        movq    %r14, %r10                  /* row i  -> a                   */
        movq    %r13, %r11                  /* row j  -> b                   */
        movq    %r15, %rdx                  /* length = j                    */
        DOT_KERNEL                          /* dot(row_i[0..j), row_j[0..j)) */

        leaq    (%r14,%r15,8), %rax         /* &A[i*n + j]                   */
        vmovsd  (%rax), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2
        vdivsd  %xmm12, %xmm2, %xmm2        /* divide by ljj                 */
        vmovsd  %xmm2, (%rax)

        addq    %r9, %r14
        decq    %rbx
        jnz     .Lrow

.Lnext:
        addq    %r9, %r13                   /* next pivot row                */
        incq    %r15                        /* j++                           */
        cmpq    %r12, %r15
        jl      .Lcol

        xorl    %eax, %eax                  /* success                       */
        jmp     .Lret

.Lfail:
        leaq    1(%r15), %rax               /* return k+1 with k = j         */

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section        .note.GNU-stack,"",@progbits
