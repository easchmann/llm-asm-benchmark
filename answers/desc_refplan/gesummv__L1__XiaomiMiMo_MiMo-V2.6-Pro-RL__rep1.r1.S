/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64:
 *   rdi = n        rsi = A       rdx = B
 *   rcx = tmp      r8  = x       r9  = y
 *   xmm0 = alpha   xmm1 = beta
 *
 * for (i = 0; i < n; i++) {
 *     s = 0.0; t = 0.0;
 *     for (j = 0; j < n; j++) {           // row-major: (i,j) -> i*n + j
 *         s += A[i][j] * x[j];
 *         t += B[i][j] * x[j];
 *     }
 *     tmp[i] = s;
 *     y[i]   = alpha * s + beta * t;
 * }
 *
 * Note: any VEX.128 instruction naming an XMM register also ZEROES the upper
 * 128 bits of the corresponding YMM register.  Therefore the vector
 * accumulators (ymm2/ymm3) are never referenced through xmm names before they
 * have been fully reduced; the scalar tail accumulates in xmm6/xmm7 instead.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* register map
         *   rdi  = n  (row stride), untouched
         *   rsi  = pointer to current row of A
         *   rdx  = pointer to current row of B
         *   rcx  = tmp, r8 = x, r9 = y, xmm0 = alpha, xmm1 = beta: untouched
         *   r10  = row index i
         *   r11  = column index j
         *   rax  = n & -4   (end of the vectorised part)
         *   ymm2 = vector partial sums of A,  ymm3 = vector partial sums of B
         *   xmm6 = running scalar sum of A,   xmm7 = running scalar sum of B
         *   xmm4 / xmm5 (ymm4 / ymm5) = scratch
         */
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = 4 * floor(n/4) */
        xorl    %r10d, %r10d            /* i = 0 */

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     /* vector sums A = 0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector sums B = 0 */
        xorl    %r11d, %r11d            /* j = 0 */

        cmpq    %rax, %r11
        jge     .Lreduce                /* n < 4: nothing to vectorise */

        .p2align 4
.Lvector:
        vmovupd (%r8,%r11,8), %ymm4                  /* x[j..j+3]           */
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5          /* A[i][j..j+3] * x    */
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5          /* B[i][j..j+3] * x    */
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvector

        /* reduce the vector accumulators BEFORE the scalar tail, so that the
           xmm-sized tail updates cannot wipe out the upper ymm lanes */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4                /* [a2 a3]             */
        vaddpd  %xmm4, %xmm2, %xmm4                  /* [a0+a2, a1+a3]      */
        vunpckhpd %xmm4, %xmm4, %xmm5                /* [a1+a3, a1+a3]      */
        vaddsd  %xmm5, %xmm4, %xmm6                  /* xmm6 = sumA         */

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm7                  /* xmm7 = sumB         */

        .p2align 4
.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lcombine
        vmovsd  (%r8,%r11,8), %xmm4                  /* x[j]                */
        vmovsd  (%rsi,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  (%rdx,%r11,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        addq    $1, %r11
        jmp     .Lscalar

.Lcombine:
        vmovsd  %xmm6, (%rcx,%r10,8)                 /* tmp[i] = sumA       */
        vmulsd  %xmm0, %xmm6, %xmm4                  /* alpha * sumA        */
        vmulsd  %xmm1, %xmm7, %xmm5                  /* beta  * sumB        */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)                  /* y[i]                */

        /* next row: advance the row pointers by 8*n bytes */
        leaq    (%rsi,%rdi,8), %rsi
        leaq    (%rdx,%rdi,8), %rdx
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
