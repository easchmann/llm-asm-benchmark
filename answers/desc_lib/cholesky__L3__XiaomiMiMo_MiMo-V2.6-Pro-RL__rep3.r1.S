/*
 * long cholesky(long n, double *A);
 *
 * A is an n x n matrix in row-major order: element (i,j) is A[i*n + j].
 * Only the lower triangle (j <= i) is read.  The lower triangle, diagonal
 * included, is overwritten with the Cholesky factor L (lower triangular,
 * positive diagonal) with A == L * L^T.  Entries strictly above the
 * diagonal are never read and never modified.
 *
 * Returns 0 on success.  If A is not positive definite, returns k+1 for
 * the smallest k such that the leading (k+1)x(k+1) block of A is not
 * positive definite; then parts of A may already be overwritten.
 *
 * System V AMD64 ABI:  n -> %rdi,  A -> %rsi,  result -> %rax.
 * Uses AVX (VEX.256/vex.128) only, no AVX-512, calls nothing.
 *
 * Note on the SIMD accumulators: scalar encodings such as `vaddsd`,
 * `vmulsd`, `vmovsd` are VEX.128 and therefore *clear the upper 128 bits*
 * of their destination ymm register.  Hence the scalar remainder of every
 * dot/sum is kept in a dedicated scalar register (%xmm7) and merged into
 * the vector partial sum only after the ymm accumulators have been fully
 * reduced to a scalar.
 */

        .section .rodata
        .align 8
.LC_one:
        .quad   0x3FF0000000000000              /* 1.0 */

        .text
        .globl  cholesky
        .type   cholesky, @function
        .p2align 4

cholesky:
        testq   %rdi, %rdi
        jle     .Lsuccess                       /* n <= 0: nothing to do */

        /* %r11 = row stride in bytes = 8*n */
        leaq    (,%rdi,8), %r11

        /* %rdi = end of the rows we walk over = &A[n][0] = A + 8*n*n */
        movq    %rdi, %rax
        imulq   %r11, %rax                      /* 8*n*n          */
        leaq    (%rsi,%rax), %rdi               /* end pointer    */

        xorl    %eax, %eax                      /* k = 0                 */
        movq    %rsi, %r8                       /* %r8 = &A[k][0]        */
        xorl    %r10d, %r10d                    /* %r10 = 8*k (col byte) */

        /* =================================================================
           k loop: column k
           ================================================================= */
.Lk_loop:
        cmpq    %rdi, %r8                       /* k == n ?              */
        jae     .Lsuccess

        leaq    -64(%r10), %r9                  /* last offset the vector
                                                   loop may use (8*k-64) */

        /* ---- S = sum_{j<k} L[k][j]^2 ------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm7, %xmm7, %xmm7             /* scalar tail accumulator */
        xorl    %ecx, %ecx                      /* byte offset j         */

.Lsq_vec:
        cmpq    %r9, %rcx                       /* room for 8 doubles?   */
        jg      .Lsq_tail
        vmovupd (%r8,%rcx), %ymm2               /* k[k..k+3]            */
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r8,%rcx), %ymm3             /* k[k+4..k+7]          */
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rcx
        jmp     .Lsq_vec

.Lsq_tail:
        cmpq    %r10, %rcx                      /* j < k ?               */
        jae     .Lsq_reduce
        vmovsd  (%r8,%rcx), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7             /* scalar side sum       */
        addq    $8, %rcx
        jmp     .Lsq_tail

.Lsq_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0             /* 8 values -> 4         */
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0             /* -> 2                  */
        vpermilpd $1, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0             /* -> 1                  */
        vaddsd  %xmm7, %xmm0, %xmm0             /* + scalar remainder =S */

        /* ---- d = A[k][k] - S --------------------------------------- */
        vmovsd  (%r8,%r10), %xmm2               /* A[k][k]               */
        vsubsd  %xmm0, %xmm2, %xmm2             /* d                     */
        vxorpd  %xmm3, %xmm3, %xmm3
        comisd  %xmm3, %xmm2
        jbe     .Lnot_pd                        /* d <= 0 or NaN         */

        vsqrtsd %xmm2, %xmm2, %xmm2             /* d = sqrt(d)           */
        vmovsd  %xmm2, (%r8,%r10)               /* A[k][k] = L[k][k]     */
        vmovsd  .LC_one(%rip), %xmm4
        vdivsd  %xmm2, %xmm4, %xmm6             /* %xmm6 = 1 / L[k][k]   */

        /* =================================================================
           i loop: L[i][k] = (A[i][k] - dot(L[i,0:k], L[k,0:k])) / L[k][k]
           ================================================================= */
        leaq    (%r8,%r11), %rdx                /* %rdx = &A[k+1][0]     */

.Li_loop:
        cmpq    %rdi, %rdx
        jae     .Lk_next

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %ecx, %ecx

.Ldot_vec:
        cmpq    %r9, %rcx
        jg      .Ldot_tail
        vmovupd (%rdx,%rcx), %ymm2              /* L[i][j..j+3]          */
        vmovupd (%r8,%rcx), %ymm3               /* L[k][j..j+3]          */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rdx,%rcx), %ymm2
        vmovupd 32(%r8,%rcx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $64, %rcx
        jmp     .Ldot_vec

.Ldot_tail:
        cmpq    %r10, %rcx
        jae     .Ldot_reduce
        vmovsd  (%rdx,%rcx), %xmm2
        vmovsd  (%r8,%rcx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7             /* scalar side sum       */
        addq    $8, %rcx
        jmp     .Ldot_tail

.Ldot_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0             /* dot in %xmm0[0]       */

        vmovsd  (%rdx,%r10), %xmm2              /* A[i][k]               */
        vsubsd  %xmm0, %xmm2, %xmm2             /* residual              */
        vmulsd  %xmm6, %xmm2, %xmm2             /* / L[k][k]             */
        vmovsd  %xmm2, (%rdx,%r10)              /* A[i][k] = L[i][k]     */

        addq    %r11, %rdx                      /* next row              */
        jmp     .Li_loop

        /* ---- next column ------------------------------------------- */
.Lk_next:
        addq    %r11, %r8                       /* row k += stride       */
        addq    $8, %r10                        /* 8*k += 8              */
        incq    %rax                            /* ++k                   */
        jmp     .Lk_loop

        /* ---- failure: return k+1 ---------------------------------- */
.Lnot_pd:
        leaq    1(%rax), %rax
        vzeroupper
        ret

        /* ---- success: return 0 ------------------------------------ */
.Lsuccess:
        xorl    %eax, %eax
        vzeroupper
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
