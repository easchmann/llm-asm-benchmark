/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n              xmm0 = alpha          xmm1 = beta
 *   rsi = A              rdx = B
 *   rcx = tmp            r8  = x               r9  = y
 *
 * A, B are n x n row-major: element (i,j) at index i*n + j.
 *
 * for each row i:
 *    tmp[i] = sum_j A[i][j] * x[j]
 *    y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* register map
         *   rdi  = n                       (used as the row stride too)
         *   rsi  = pointer to current row of A   (advanced by 8*n each row)
         *   rdx  = pointer to current row of B   (advanced by 8*n each row)
         *   rcx  = tmp, r8 = x, r9 = y           (never changed)
         *   r10  = row index i
         *   r11  = column index j
         *   rax  = n & -4  (limit of the vectorised part)
         *   xmm0 = alpha, xmm1 = beta            (never changed)
         *   ymm2 = partial sums for A,  ymm3 = partial sums for B
         *   ymm4 / ymm5 = scratch
         */
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = 4 * floor(n/4) */
        xorl    %r10d, %r10d            /* i = 0 */

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     /* sumA = 0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* sumB = 0 */
        xorl    %r11d, %r11d            /* j = 0 */

        cmpq    %rax, %r11
        jge     .Lscalar                /* n < 4: nothing to vectorise */

        .p2align 4
.Lvector:
        vmovupd (%r8,%r11,8), %ymm4                  /* x[j..j+3]      */
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5          /* A[i][..] * x   */
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5          /* B[i][..] * x   */
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvector

        .p2align 4
.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lreduce
        vmovsd  (%r8,%r11,8), %xmm4                  /* x[j]           */
        vmovsd  (%rsi,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $1, %r11
        jmp     .Lscalar

.Lreduce:
        /* horizontal reduction: [a0 a1 a2 a3] -> a0+a1+a2+a3 in the low qword */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2                  /* [a0+a2, a1+a3] */
        vunpckhpd %xmm2, %xmm2, %xmm5                /* [a1+a3, ...]   */
        vaddsd  %xmm5, %xmm2, %xmm2                  /* total for A    */

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3                  /* total for B    */

        vmovsd  %xmm2, (%rcx,%r10,8)                 /* tmp[i] = sumA  */
        vmulsd  %xmm0, %xmm2, %xmm4                  /* alpha * sumA   */
        vmulsd  %xmm1, %xmm3, %xmm5                  /* beta  * sumB   */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)                  /* y[i]           */

        /* next row: advance the row pointers by 8*n */
        leaq    (%rsi,%rdi,8), %rsi
        leaq    (%rdx,%rdi,8), %rdx
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
