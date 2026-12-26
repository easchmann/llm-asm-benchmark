/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation  A = L L^T  of a symmetric matrix stored
 * row-major (element (i,j) is A[i*n + j]).  Only the lower triangle (i >= j)
 * is read/written; entries with i < j are left untouched.
 *
 * On success 0 is returned.  If the leading (k+1)x(k+1) principal submatrix
 * is not positive definite for the smallest such k, k+1 is returned (in that
 * case the matrix is only partly overwritten).
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).  No other function is
 * called.  AVX (VEX) floating point instructions are used.
 *
 * Algorithm: left-looking column update.  Only column j is ever written, and
 * every entry A[i*n+j] (i >= j) is still holding its original value when that
 * column is processed, so no temporary storage is needed.
 *
 *     s       = A[j][j] - sum(p<j) L[j][p]^2
 *     L[j][j] = sqrt(s)                       (needs s > 0)
 *     L[i][j] = (A[i][j] - sum(p<j) L[i][p]*L[j][p]) / L[j][j]    (i > j)
 */

/* -------------------------------------------------------------------------
 * DOT_KERNEL
 *
 * %r10 : pointer to the first row segment (a)
 * %r11 : pointer to the second row segment (b, the pivot row)
 * %rdx : number of double precision elements
 * result (sum_p a[p]*b[p]) is returned in the low qword of %xmm0
 * clobbers: %r10, %r11, %rdx, %ymm0..%ymm7, %xmm8
 * ------------------------------------------------------------------------- */
        .macro  DOT_KERNEL
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vpxor   %xmm8, %xmm8, %xmm8

        cmpq    $16, %rdx
        jb      2f                      /* less than 16 elements */
1:      /* main loop: 16 elements per iteration, 4 independent accumulators */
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
5:      /* vertical + horizontal reduction of the 16 (+ tail) partial sums */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0
        .endm

        .text
        .p2align        5
        .globl          cholesky
        .type           cholesky, @function
cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Lzero                  /* n <= 0: nothing to do */

        movq    %rdi, %r12              /* r12 = n                       */
        movq    %rdi, %r9
        shlq    $3, %r9                 /* r9  = 8*n = row stride (bytes)*/
        movq    %rsi, %r13              /* r13 = start of row j          */
        xorl    %r15d, %r15d            /* r15 = j = 0                   */

.Lcol:
        /* -----------------------------------------------------------------
         * diagonal:  s = A[j][j] - sum_{p<j} L[j][p]^2
         * ----------------------------------------------------------------- */
        movq    %r13, %r10
        movq    %r13, %r11
        movq    %r15, %rdx              /* length = j                    */
        DOT_KERNEL                      /* %xmm0 = sum L[j][p]^2         */

        leaq    (%r13,%r15,8), %rax     /* rax = &A[j*n + j]             */
        vmovsd  (%rax), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2     /* s = A[j][j] - dot             */

        vxorpd  %xmm11, %xmm11, %xmm11  /* 0.0                           */
        vcomisd %xmm11, %xmm2
        jbe     .Lfail                  /* s <= 0 or NaN: not positive   */

        vsqrtsd (%rax), %xmm3, %xmm3    /* ljj = sqrt(s)                 */
        vmovsd  %xmm3, (%rax)           /* store L[j][j]                 */
        vmovsd  .Lone(%rip), %xmm4
        vdivsd  %xmm3, %xmm4, %xmm10    /* xmm10 = 1.0 / ljj             */

        /* -----------------------------------------------------------------
         * rows below: L[i][j] = (A[i][j] - dot(row_i, row_j)) / ljj
         * ----------------------------------------------------------------- */
        leaq    (%r13,%r9), %r14        /* r14 = row j+1                 */
        movq    %r12, %rbx
        subq    %r15, %rbx
        decq    %rbx                    /* rbx = n - j - 1 rows          */
        testq   %rbx, %rbx
        jle     .Lnext

.Lrow:
        prefetcht0 (%r14,%r9,1)          /* fetch the following row        */
        movq    %r14, %r10
        movq    %r13, %r11
        movq    %r15, %rdx              /* length = j                    */
        DOT_KERNEL                      /* dot(row_i[0..j), row_j[0..j)) */

        leaq    (%r14,%r15,8), %rax     /* &A[i*n + j]                   */
        vmovsd  (%rax), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2
        vmulsd  %xmm2, %xmm10, %xmm2    /* divide by ljj                 */
        vmovsd  %xmm2, (%rax)

        addq    %r9, %r14
        decq    %rbx
        jnz     .Lrow

.Lnext:
        addq    %r9, %r13               /* next pivot row                */
        incq    %r15                    /* j++                           */
        cmpq    %r12, %r15
        jl      .Lcol

.Lzero:
        xorl    %eax, %eax              /* success                       */
        jmp     .Lret

.Lfail:
        leaq    1(%r15), %rax           /* return k+1 with k = j         */

.Lret:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   cholesky, .-cholesky

        .section        .rodata
        .align  8
.Lone:
        .double 1.0

        .section        .note.GNU-stack,"",@progbits
