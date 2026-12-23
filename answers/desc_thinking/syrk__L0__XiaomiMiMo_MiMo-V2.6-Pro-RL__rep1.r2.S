/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64 ABI
 *      rdi = n            rsi = m
 *      xmm0 = alpha       xmm1 = beta
 *      rdx = C            rcx = A
 *
 *  C is n x n, A is n x m, both row major.  Only C[i][j] with j <= i is
 *  written; everything else is left untouched.  C and A do not overlap.
 *
 *  The arithmetic is identical to
 *
 *      for (i = 0; i < n; i++) {
 *          for (j = 0; j <= i; j++)     C[i][j] *= beta;
 *          for (k = 0; k < m; k++) {
 *              double t = alpha * A[i][k];
 *              for (j = 0; j <= i; j++) C[i][j] += t * A[j][k];
 *          }
 *      }
 *
 *  Every element accumulates the contributions for k = 0,1,...,m-1 in exactly
 *  that order and every scalar operation rounds like the plain C code, so the
 *  stored results are bit-identical to the reference loop nest.
 *
 *  Register map
 *      r14 = n          r13 = m
 *      rbp = 8*n        r8 = 8*m          r9 = 3*8*m
 *      r15 = A base     rdi = &C[i][0]    rsi = &A[i][0]
 *      rbx = i+1        r12 = block/tail counter
 *      r11 = &C[i][jb]  rcx = &A[jb][k]   rdx = &A[jb+4][k]
 *      rax = &A[i][k]   r10 = k counter
 *      xmm12 = alpha    xmm15 = beta      ymm13 = beta broadcast
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* n                           */
        movq    %rsi, %r13              /* m                           */
        movq    %rdx, %rdi              /* C base                      */
        movq    %rcx, %r15              /* A base                      */

        vmovapd %xmm0, %xmm12           /* alpha                       */
        vmovapd %xmm1, %xmm15           /* beta                        */
        vbroadcastsd %xmm15, %ymm13     /* beta, beta, beta, beta      */

        testq   %r14, %r14
        jle     .Lret

        movq    %r13, %r8
        shlq    $3, %r8                 /* r8  = 8*m  (A row stride)   */
        leaq    (%r8,%r8,2), %r9        /* r9  = 3*8*m                 */
        movq    %r14, %rbp
        shlq    $3, %rbp                /* rbp = 8*n  (C row stride)   */

        movq    %r15, %rsi              /* rsi = &A[i][0]              */
        movq    $1, %rbx                /* rbx = i+1 (row length)      */

        .p2align 4
.Lrow:
        /* ------------------------------------------------------------
         *  C[i, 0..i] *= beta        (i = rbx-1)
         * ------------------------------------------------------------ */
        movq    %rdi, %rcx              /* p = &C[i][0]                */
        movq    %rbx, %rax
        shrq    $2, %rax                /* 4 elements at a time        */
        je      .Lscale_tail
        .p2align 4
.Lscale_vec:
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jne     .Lscale_vec
.Lscale_tail:
        movq    %rbx, %rax
        andq    $3, %rax                /* remaining 0..3 elements     */
        je      .Lscale_done
.Lscale_s:
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .Lscale_s
.Lscale_done:
        testq   %r13, %r13              /* m <= 0: nothing to add      */
        jle     .Lrow_next

        /* ------------------------------------------------------------
         *  C[i, j] += alpha * A[i,k] * A[j,k],  j = 0..i
         *
         *  Eight columns of j at a time (two ymm accumulators).  For a
         *  fixed C element the additions are executed for
         *  k = 0,1,...,m-1 in that order, exactly like the C reference.
         * ------------------------------------------------------------ */
        movq    %rbx, %r12
        shrq    $3, %r12                /* number of 8-wide blocks     */
        je      .Lupd_tail

        movq    %rdi, %r11              /* r11 = &C[i][jb]             */
        movq    %r15, %rcx              /* rcx = &A[jb][0]  (jb = 0)   */
        .p2align 4
.Lblk:
        leaq    (%rcx,%r8,4), %rdx      /* rdx = &A[jb+4][0]           */
        movq    %rsi, %rax              /* rax = &A[i][0]              */
        movq    %r13, %r10              /* k counter = m               */

        vmovupd (%r11), %ymm4           /* acc0 = C[i, jb   .. jb+3]   */
        vmovupd 32(%r11), %ymm5         /* acc1 = C[i, jb+4 .. jb+7]   */

        .p2align 4
.Lk:
        vmulsd  (%rax), %xmm12, %xmm3   /* t = alpha * A[i][k]         */
        vbroadcastsd %xmm3, %ymm3

        /* A[jb .. jb+3, k] gathered into ymm0 */
        vmovsd  (%rcx), %xmm0
        vmovhpd (%rcx,%r8), %xmm0, %xmm0
        vmovsd  (%rcx,%r8,2), %xmm1
        vmovhpd (%rcx,%r9), %xmm1, %xmm1
        vinsertf128 $1, %xmm1, %ymm0, %ymm0

        /* A[jb+4 .. jb+7, k] gathered into ymm1 */
        vmovsd  (%rdx), %xmm1
        vmovhpd (%rdx,%r8), %xmm1, %xmm1
        vmovsd  (%rdx,%r8,2), %xmm2
        vmovhpd (%rdx,%r9), %xmm2, %xmm2
        vinsertf128 $1, %xmm2, %ymm1, %ymm1

        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5

        addq    $8, %rax                /* next k                      */
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r10
        jne     .Lk

        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, 32(%r11)

        /* next column block:  rcx currently = &A[jb+1][0]              */
        leaq    (%rcx,%r8,8), %rcx      /* -> &A[jb+8][0]              */
        subq    %r8, %rcx
        addq    $64, %r11
        decq    %r12
        jne     .Lblk

        /* ------------------------------------------------------------
         *  tail: the remaining w = (i+1) & 7 columns, scalar
         * ------------------------------------------------------------ */
.Lupd_tail:
        movq    %rbx, %r12
        andq    $7, %r12
        je      .Lrow_next

        movq    %rbx, %rax
        andq    $-8, %rax               /* jb = (i+1) & ~7             */
        leaq    (%rdi,%rax,8), %r11     /* &C[i][jb]                   */
        imulq   %r8, %rax
        addq    %r15, %rax              /* &A[jb][0]                   */
        .p2align 4
.Ltail:
        vmovsd  (%r11), %xmm4
        movq    %rsi, %rdx              /* &A[i][0]                    */
        movq    %rax, %rcx              /* &A[jb][0]                   */
        movq    %r13, %r10
        .p2align 4
.Ltail_k:
        vmulsd  (%rdx), %xmm12, %xmm3   /* alpha * A[i][k]             */
        vmulsd  (%rcx), %xmm3, %xmm3    /* * A[jb][k]                  */
        vaddsd  %xmm3, %xmm4, %xmm4     /* C[i][jb] += ...             */
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r10
        jne     .Ltail_k
        vmovsd  %xmm4, (%r11)
        addq    $8, %r11                /* next column of C            */
        addq    %r8, %rax               /* next row of A               */
        decq    %r12
        jne     .Ltail

        /* ------------------------------------------------------------
         *  next row
         * ------------------------------------------------------------ */
.Lrow_next:
        addq    %r8, %rsi               /* &A[i+1][0]                  */
        addq    %rbp, %rdi              /* &C[i+1][0]                  */
        incq    %rbx                    /* length = i+2                */
        cmpq    %r14, %rbx
        jle     .Lrow

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
