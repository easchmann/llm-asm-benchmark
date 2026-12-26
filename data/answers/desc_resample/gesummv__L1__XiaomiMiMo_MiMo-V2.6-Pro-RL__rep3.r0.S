/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi  = n            (long)
 *   xmm0 = alpha        (double)
 *   xmm1 = beta         (double)
 *   rsi  = A            (n x n, row-major)
 *   rdx  = B            (n x n, row-major)
 *   rcx  = tmp          (n)
 *   r8   = x            (n, read-only)
 *   r9   = y            (n, output)
 *
 * For every row i:
 *      tmp[i] = sum_j A[i][j] * x[j]
 *      y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Inner loops use 256-bit AVX vectorisation (8 doubles per iteration,
 * two independent accumulators per matrix for ILP); leftovers are
 * accumulated with scalar SSE2/AVX double precision code.
 * A and B pointers walk exactly one row per row-iteration, so no index
 * arithmetic by n is needed inside the loop.
 * Only AVX/AVX2-class instructions are used (no AVX-512, no FMA), and no
 * other function is called.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %rbx
        subq    $16, %rsp

        vmovsd  %xmm0, (%rsp)           /* alpha */
        vmovsd  %xmm1, 8(%rsp)          /* beta  */

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %rbx              /* rbx = n                     */
        movq    %rdi, %r11
        shlq    $3,  %r11               /* r11 = n*8 = row stride      */

        /* rdi becomes the row counter (starts at n) */

        .p2align 4
.Lrow:
        /* zero the row accumulators */
        vxorpd  %ymm8,  %ymm8,  %ymm8   /* A, block 0 */
        vxorpd  %ymm9,  %ymm9,  %ymm9   /* A, block 1 */
        vxorpd  %ymm10, %ymm10, %ymm10  /* B, block 0 */
        vxorpd  %ymm11, %ymm11, %ymm11  /* B, block 1 */
        vxorpd  %xmm6,  %xmm6,  %xmm6   /* A scalar tail */
        vxorpd  %xmm7,  %xmm7,  %xmm7   /* B scalar tail */

        movq    %r8, %rax               /* rax = &x[0]                 */
        movq    %rbx, %r10
        shrq    $3, %r10                /* main iterations = n / 8     */
        je      .Ltail

        .p2align 4
.Lvec8:
        vmovupd (%rax),   %ymm3         /* x[j .. j+3]   */
        vmovupd 32(%rax), %ymm4         /* x[j+4 .. j+7] */
        vmovupd (%rsi),   %ymm0         /* A[i][j .. j+3]   */
        vmovupd 32(%rsi), %ymm1         /* A[i][j+4 .. j+7] */
        vmovupd (%rdx),   %ymm2         /* B[i][j .. j+3]   */
        vmovupd 32(%rdx), %ymm5         /* B[i][j+4 .. j+7] */

        vmulpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm5, %ymm5

        vaddpd  %ymm0, %ymm8,  %ymm8
        vaddpd  %ymm1, %ymm9,  %ymm9
        vaddpd  %ymm2, %ymm10, %ymm10
        vaddpd  %ymm5, %ymm11, %ymm11

        addq    $64, %rax
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %r10
        jne     .Lvec8

        .p2align 4
.Ltail:
        movq    %rbx, %r10
        andl    $7, %r10d               /* leftover = n mod 8          */
        je      .Lreduce

.Ltail1:
        vmovsd  (%rax), %xmm3           /* x[j]    */
        vmovsd  (%rsi), %xmm0           /* A[i][j] */
        vmovsd  (%rdx), %xmm2           /* B[i][j] */

        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7

        addq    $8, %rax
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r10
        jne     .Ltail1

        .p2align 4
.Lreduce:
        /* ---- horizontal reduction for sums of A ---- */
        vextractf128 $1, %ymm8,  %xmm2
        vextractf128 $1, %ymm9,  %xmm3
        vaddpd  %xmm8, %xmm2, %xmm2
        vaddpd  %xmm9, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm6, %xmm2, %xmm2     /* xmm2 = sum_j A[i][j]*x[j]  */

        /* ---- horizontal reduction for sums of B ---- */
        vextractf128 $1, %ymm10, %xmm3
        vextractf128 $1, %ymm11, %xmm4
        vaddpd  %xmm10, %xmm3, %xmm3
        vaddpd  %xmm11, %xmm4, %xmm4
        vaddpd  %xmm4,  %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm7, %xmm3, %xmm3     /* xmm3 = sum_j B[i][j]*x[j]  */

        /* ---- store tmp[i] and compute y[i] = alpha*tmp[i] + beta*sumB ---- */
        vmovsd  %xmm2, (%rcx)           /* tmp[i]                      */
        vmulsd  (%rsp), %xmm2, %xmm4    /* alpha * tmp[i]              */
        vmulsd  8(%rsp), %xmm3, %xmm5   /* beta  * sumB                */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)            /* y[i]                        */

        addq    $8, %rcx                /* next tmp element            */
        addq    $8, %r9                 /* next y element              */
        /* rsi and rdx already advanced by exactly n*8 -> start of next row */
        decq    %rdi
        jne     .Lrow

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
