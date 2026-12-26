/*
 * gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 argument registers:
 *   rdi  : n           (number of rows/cols, n >= 1)
 *   xmm0 : alpha
 *   xmm1 : beta
 *   rsi  : A           (n x n, row major)
 *   rdx  : B           (n x n, row major)
 *   rcx  : tmp         (scratch, length n)
 *   r8   : x           (length n)
 *   r9   : y           (length n, output only)
 *
 * A/B are stored row major, i.e. element (i,j) lives at base + (i*n + j)*8.
 * Per row i the dot products  sum_j A[i,j]*x[j]  and  sum_j B[i,j]*x[j]
 * are evaluated with 4-wide AVX vectors, then reduced horizontally.
 * Only SSE2/AVX instructions are used (no AVX-512, no calls).
 */

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        movq    %rdi, %r10            /* r10 = n                     */
        xorl    %r11d, %r11d          /* r11 = i = 0                 */
        testq   %r10, %r10
        je      .Ldone

        .p2align 4
.Lrow:                                  /* for i = 0 .. n-1            */
        vxorpd  %ymm5, %ymm5, %ymm5     /* vector acc. for A*x         */
        vxorpd  %ymm6, %ymm6, %ymm6     /* vector acc. for B*x         */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar tail acc. (A*x)      */
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail acc. (B*x)      */

        movq    %r8, %rdi               /* restart x at its base       */
        movq    %r10, %rax
        shrq    $2, %rax                /* n / 4 vector iterations     */
        je      .Ltail

        .p2align 4
.Lvec:                                  /* process 4 columns / step    */
        vmovupd (%rsi), %ymm2           /* A[i, j .. j+3]              */
        vmovupd (%rdx), %ymm3           /* B[i, j .. j+3]              */
        vmovupd (%rdi), %ymm4           /* x[j .. j+3]                 */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm6, %ymm6
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rdi
        decq    %rax
        jne     .Lvec

.Ltail:                                 /* n & 3 trailing elements     */
        movq    %r10, %rax
        andq    $3, %rax
        je      .Lsum
.Ltail_loop:
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmovsd  (%rdi), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7     /* never mixes into ymm5/6     */
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rdi
        decq    %rax
        jne     .Ltail_loop

.Lsum:                                  /* horizontal reductions       */
        vextractf128 $1, %ymm5, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5
        vaddsd  %xmm7, %xmm5, %xmm5     /* tmp[i] = sum_j A[i,j]*x[j]  */
        vmovsd  %xmm5, (%rcx)

        vextractf128 $1, %ymm6, %xmm3
        vaddpd  %xmm3, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vaddsd  %xmm8, %xmm6, %xmm6     /* sum_j B[i,j]*x[j]           */

        vmulsd  %xmm5, %xmm0, %xmm5     /* alpha * tmp[i]              */
        vmulsd  %xmm6, %xmm1, %xmm6     /* beta  * (B*x)[i]            */
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9)

        addq    $8, %rcx                /* rsi/rdx already point to    */
        addq    $8, %r9                 /* the first column of row i+1 */
        incq    %r11
        cmpq    %r10, %r11
        jne     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
