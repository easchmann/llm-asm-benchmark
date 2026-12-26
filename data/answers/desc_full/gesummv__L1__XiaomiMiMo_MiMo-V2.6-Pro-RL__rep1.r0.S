/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 arguments:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A row-major n*n, rdx = B row-major n*n,
 *   rcx = tmp, r8 = x, r9 = y   (all length n)
 *
 * Uses only SSE2/AVX/AVX2 instructions, no calls, no stack, no
 * callee-saved registers touched.  Inner loop processes 8 doubles per
 * iteration (two 4-wide AVX blocks) with two independent accumulators per
 * matrix to break the serial add dependency chain; remaining 4 and scalar
 * tail elements are handled separately.
 *
 * Register map:
 *   rdi = n              r11 = remaining rows
 *   rsi = A row pointer  rdx = B row pointer
 *   rcx = tmp pointer    r9  = y pointer
 *   r8  = x base         r10 = column index j
 *   rax = block counter  xmm12 = alpha  xmm13 = beta
 *   ymm0/ymm2 = A accumulators (blocks 0/1)
 *   ymm4/ymm6 = B accumulators (blocks 0/1)
 *   xmm10 = scalar-tail sum of A row, xmm14 = scalar-tail sum of B row
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vzeroupper

        vmovapd  %xmm0, %xmm12              /* keep alpha */
        vmovapd  %xmm1, %xmm13              /* keep beta  */

        movq     %rdi, %r11                 /* rows left = n */

.Lrow:
        /* zero the accumulators for this row */
        vxorpd   %ymm0, %ymm0, %ymm0        /* A, block 0 */
        vxorpd   %ymm2, %ymm2, %ymm2        /* A, block 1 */
        vxorpd   %ymm4, %ymm4, %ymm4        /* B, block 0 */
        vxorpd   %ymm6, %ymm6, %ymm6        /* B, block 1 */
        vxorpd   %ymm10, %ymm10, %ymm10     /* scalar tail, A */
        vxorpd   %ymm14, %ymm14, %ymm14     /* scalar tail, B */

        xorl     %r10d, %r10d               /* j = 0 */
        movq     %rdi, %rax
        shrq     $3, %rax                   /* number of 8-wide blocks */
        testq    %rax, %rax
        jz       .Ltry4

        .p2align 4
.Lloop8:
        vmovupd  (%r8,%r10,8), %ymm8        /* x[j..j+3]   */
        vmovupd  32(%r8,%r10,8), %ymm9      /* x[j+4..j+7] */

        vmovupd  (%rsi,%r10,8), %ymm1       /* A[i][j..j+3]   */
        vmovupd  32(%rsi,%r10,8), %ymm3     /* A[i][j+4..j+7] */
        vmulpd   %ymm8, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm0, %ymm0
        vmulpd   %ymm9, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm2, %ymm2

        vmovupd  (%rdx,%r10,8), %ymm5       /* B[i][j..j+3]   */
        vmovupd  32(%rdx,%r10,8), %ymm7     /* B[i][j+4..j+7] */
        vmulpd   %ymm8, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm4, %ymm4
        vmulpd   %ymm9, %ymm7, %ymm7
        vaddpd   %ymm7, %ymm6, %ymm6

        addq     $8, %r10
        decq     %rax
        jnz      .Lloop8

.Ltry4:
        /* one remaining 4-wide block, if any */
        movq     %rdi, %rax
        subq     %r10, %rax                 /* n - j */
        cmpq     $4, %rax
        jl       .Lscalar

        vmovupd  (%r8,%r10,8), %ymm8
        vmovupd  (%rsi,%r10,8), %ymm1
        vmovupd  (%rdx,%r10,8), %ymm5
        vmulpd   %ymm8, %ymm1, %ymm1
        vaddpd   %ymm1, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm4, %ymm4

        addq     $4, %r10

.Lscalar:
        cmpq     %rdi, %r10
        jge      .Lreduce

        .p2align 4
.Lscalar_loop:
        vmovsd   (%r8,%r10,8), %xmm8        /* x[j] */
        vmovsd   (%rsi,%r10,8), %xmm1       /* A[i][j] */
        vmulsd   %xmm8, %xmm1, %xmm1
        vaddsd   %xmm1, %xmm10, %xmm10
        vmovsd   (%rdx,%r10,8), %xmm5       /* B[i][j] */
        vmulsd   %xmm8, %xmm5, %xmm5
        vaddsd   %xmm5, %xmm14, %xmm14

        addq     $1, %r10
        cmpq     %rdi, %r10
        jl       .Lscalar_loop

.Lreduce:
        /* reduce A row sum: ymm0 + ymm2 + xmm10 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0
        vextractf128 $1, %ymm2, %xmm3
        vaddpd   %xmm3, %xmm2, %xmm2
        vaddpd   %xmm2, %xmm0, %xmm0
        vhaddpd  %xmm0, %xmm0, %xmm0
        vaddsd   %xmm10, %xmm0, %xmm0       /* sumA */

        /* reduce B row sum: ymm4 + ymm6 + xmm14 */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd   %xmm5, %xmm4, %xmm4
        vextractf128 $1, %ymm6, %xmm7
        vaddpd   %xmm7, %xmm6, %xmm6
        vaddpd   %xmm6, %xmm4, %xmm4
        vhaddpd  %xmm4, %xmm4, %xmm4
        vaddsd   %xmm14, %xmm4, %xmm4       /* sumB */

        /* tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB */
        vmovsd   %xmm0, (%rcx)
        vmulsd   %xmm12, %xmm0, %xmm0       /* alpha * sumA */
        vmulsd   %xmm13, %xmm4, %xmm4       /* beta  * sumB */
        vaddsd   %xmm4, %xmm0, %xmm0
        vmovsd   %xmm0, (%r9)

        /* advance row pointers */
        addq     $8, %rcx
        addq     $8, %r9
        leaq     (%rsi,%rdi,8), %rsi        /* A += n */
        leaq     (%rdx,%rdi,8), %rdx        /* B += n */

        decq     %r11
        jnz      .Lrow

        vzeroupper
        ret

        .size    gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
