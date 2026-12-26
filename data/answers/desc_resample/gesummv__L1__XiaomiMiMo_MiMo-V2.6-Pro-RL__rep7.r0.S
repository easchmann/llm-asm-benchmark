/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A, B are n x n, row-major; tmp, x, y have n elements.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %r12                    /* save n here (callee preserved) */
        movq    %rdi, %r12              /* r12 = n                        */
        vmovapd %xmm0, %xmm14           /* alpha                          */
        vmovapd %xmm1, %xmm15           /* beta                           */
        leaq    (,%rdi,8), %r10         /* row stride in bytes            */
        movq    %r12, %r11              /* rows left                      */
        testq   %r11, %r11
        jle     .Ldone

        .p2align 4
.Lrow:
        vpxor   %ymm0, %ymm0, %ymm0     /* A*x partial sums [j+0..j+3]    */
        vpxor   %ymm1, %ymm1, %ymm1     /* A*x partial sums [j+4..j+7]    */
        vpxor   %ymm2, %ymm2, %ymm2     /* B*x partial sums [j+0..j+3]    */
        vpxor   %ymm3, %ymm3, %ymm3     /* B*x partial sums [j+4..j+7]    */

        movq    %r12, %rdi              /* j counter = n                  */
        movq    %r8, %rax               /* restart scan of x              */

        cmpq    $8, %rdi
        jb      .Llt8

        .p2align 4
.Lv2:
        vmovupd (%rsi), %ymm4           /* A[i][j+0..j+3]                 */
        vmovupd 32(%rsi), %ymm5         /* A[i][j+4..j+7]                 */
        vmovupd (%rax), %ymm6           /* x[j+0..j+3]                    */
        vmovupd 32(%rax), %ymm7         /* x[j+4..j+7]                    */
        vmovupd (%rdx), %ymm8           /* B[i][j+0..j+3]                 */
        vmovupd 32(%rdx), %ymm9         /* B[i][j+4..j+7]                 */

        vmulpd  %ymm6, %ymm4, %ymm10    /* A * x                          */
        vmulpd  %ymm7, %ymm5, %ymm11
        vmulpd  %ymm6, %ymm8, %ymm12    /* B * x                          */
        vmulpd  %ymm7, %ymm9, %ymm13

        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm1, %ymm1
        vaddpd  %ymm12, %ymm2, %ymm2
        vaddpd  %ymm13, %ymm3, %ymm3

        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %rax
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lv2

.Llt8:
        cmpq    $4, %rdi
        jb      .Llt4
        vmovupd (%rsi), %ymm4           /* one more packed block of 4     */
        vmovupd (%rax), %ymm6
        vmovupd (%rdx), %ymm8
        vmulpd  %ymm6, %ymm4, %ymm10
        vmulpd  %ymm6, %ymm8, %ymm12
        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm12, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4, %rdi

.Llt4:
        vpxor   %xmm11, %xmm11, %xmm11  /* scalar tail sums (always set!) */
        vpxor   %xmm12, %xmm12, %xmm12
        testq   %rdi, %rdi
        jz      .Lreduce

.Lsc:
        vmovsd  (%rsi), %xmm4           /* A[i][j]                        */
        vmovsd  (%rax), %xmm5           /* x[j]                           */
        vmovsd  (%rdx), %xmm6           /* B[i][j]                        */
        vmulsd  %xmm5, %xmm4, %xmm7
        vmulsd  %xmm5, %xmm6, %xmm8
        vaddsd  %xmm7, %xmm11, %xmm11
        vaddsd  %xmm8, %xmm12, %xmm12
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rax
        subq    $1, %rdi
        jnz     .Lsc

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     /* join the two A accumulators    */
        vaddpd  %ymm3, %ymm2, %ymm2     /* join the two B accumulators    */
        vextractf128 $1, %ymm0, %xmm4
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm2, %xmm2
        vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = sum(A row * x)       */
        vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = sum(B row * x)       */
        vaddsd  %xmm11, %xmm0, %xmm0    /* plus scalar tail contributions */
        vaddsd  %xmm12, %xmm2, %xmm2

        vmovsd  %xmm0, (%rcx)           /* tmp[i] = sumA                  */
        vmulsd  %xmm0, %xmm14, %xmm3    /* alpha * tmp[i]                 */
        vmulsd  %xmm2, %xmm15, %xmm2    /* beta  * sumB                   */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)            /* y[i] = alpha*tmp[i] + beta*sumB*/

        addq    $8, %rcx                /* next tmp element               */
        addq    $8, %r9                 /* next y element                 */
        subq    $1, %r11                /* (rsi, rdx already at next row) */
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r12
        ret
        .size   gesummv, .-gesummv

        .section        .note.GNU-stack,"",@progbits
