/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *  A, B : n x n, row-major  -> element (i,j) at i*n + j
 *  tmp, x, y : length n
 *
 *  for each row i:
 *      tmp[i] = sum_j A[i][j]*x[j]
 *      y[i]   = sum_j B[i][j]*x[j]
 *      y[i]   = alpha*tmp[i] + beta*y[i]
 *
 * System V AMD64 ABI registers used:
 *   %rdi = n      %xmm0 = alpha  %xmm1 = beta
 *   %rsi = A      %rdx = B       %rcx = tmp
 *   %r8  = x      %r9  = y
 *
 * Both matrix rows of a given i (A row and B row) are processed together,
 * 4 doubles at a time with 256-bit AVX2/FMA accumulators, a scalar
 * 0..3 element tail finishes the row, and tmp[i] is written as scratch.
 *
 * BUG FIX: the A/B row pointers already advance by exactly n doubles while a
 * row is consumed, so they already point to the next row at the end of the
 * iteration.  The previous version added the row stride once more and thus
 * skipped a row on every iteration (only row 0 was correct).
 */

        .text
        .p2align 5
        .globl  gesummv
        .type   gesummv,@function
gesummv:
        pushq   %r12
        pushq   %r13

        vmovapd %xmm0, %xmm12            /* keep alpha  */
        vmovapd %xmm1, %xmm13            /* keep beta   */

        movq    %rdi, %r12
        shrq    $2, %r12                 /* r12 = n/4 : 4-wide chunks per row */
        movq    %rdi, %r13
        andq    $3, %r13                 /* r13 = n%4 : scalar tail per row   */

        /* %rdi is now used as a row counter */

        .p2align 4
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0      /* accA0 */
        vxorpd  %ymm1, %ymm1, %ymm1      /* accB0 */
        vxorpd  %ymm6, %ymm6, %ymm6      /* accA1 */
        vxorpd  %ymm7, %ymm7, %ymm7      /* accB1 */

        movq    %r8, %rax                /* running x pointer       */
        movq    %r12, %r10               /* chunk counter           */
        testq   %r10, %r10
        je      .Lreduce

        testb   $1, %r10b                /* odd number of chunks?   */
        je      .Lvloop2

        /* ---- peel one 4-wide chunk when the chunk count is odd ---- */
        vmovupd (%rax), %ymm2
        vmovupd (%rsi), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0              /* accA0 += A*x */
        vmovupd (%rdx), %ymm4
        vfmadd231pd %ymm4, %ymm2, %ymm1              /* accB0 += B*x */
        addq    $32, %rax
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r10
        je      .Lreduce

        .p2align 4
.Lvloop2:
        vmovupd (%rax), %ymm2                        /* x[j..j+3]   */
        vmovupd (%rsi), %ymm3                        /* A row chunk */
        vfmadd231pd %ymm3, %ymm2, %ymm0
        vmovupd (%rdx), %ymm4                        /* B row chunk */
        vfmadd231pd %ymm4, %ymm2, %ymm1

        vmovupd 32(%rax), %ymm5                      /* x[j+4..j+7] */
        vmovupd 32(%rsi), %ymm8
        vfmadd231pd %ymm8, %ymm5, %ymm6
        vmovupd 32(%rdx), %ymm9
        vfmadd231pd %ymm9, %ymm5, %ymm7

        addq    $64, %rax
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $2, %r10
        jnz     .Lvloop2

        /* ---- horizontal reductions of the vector accumulators ---- */
.Lreduce:
        vaddpd  %ymm6, %ymm0, %ymm0                   /* combine streams */
        vaddpd  %ymm7, %ymm1, %ymm1

        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0                   /* xmm0 = sum A[i][j]*x[j] */

        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1                   /* xmm1 = sum B[i][j]*x[j] */

        /* ---- scalar tail (0..3 elements) ---- */
        movq    %r13, %r10
        testq   %r10, %r10
        je      .Lcombine
        .p2align 4
.Lsloop:
        vmovsd  (%rax), %xmm2                         /* x[j]    */
        vmovsd  (%rsi), %xmm3                         /* A[i][j] */
        vfmadd231sd %xmm3, %xmm2, %xmm0
        vmovsd  (%rdx), %xmm4                         /* B[i][j] */
        vfmadd231sd %xmm4, %xmm2, %xmm1
        addq    $8, %rax
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r10
        jnz     .Lsloop

        /* ---- final scaling and stores ---- */
.Lcombine:
        vmovsd  %xmm0, (%rcx)                         /* tmp[i]        */
        vmulsd  %xmm13, %xmm1, %xmm2                  /* beta * sumB   */
        vfmadd231sd %xmm12, %xmm0, %xmm2              /* + alpha*sumA  */
        vmovsd  %xmm2, (%r9)                          /* y[i]          */

        addq    $8, %rcx
        addq    $8, %r9

        /*
         * %rsi and %rdx have advanced by exactly n doubles while the row was
         * consumed, so they already point at the *next* row here.  Do NOT add
         * the row stride again.
         */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r13
        popq    %r12
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
