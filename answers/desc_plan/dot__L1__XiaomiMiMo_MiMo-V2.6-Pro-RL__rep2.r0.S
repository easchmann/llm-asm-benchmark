/*  double dot(long n, const double *x, const double *y);
 *
 *  Computes sum over i of x[i] * y[i].
 *  System V AMD64: n = %rdi, x = %rsi, y = %rdx, result in %xmm0.
 *  AVX2 (8 doubles/iteration, two accumulators) + 4/2/1 element tails.
 *  Unaligned loads throughout; never reads past x[n-1] / y[n-1].
 */

        .text
        .globl  dot
        .type   dot, @function

dot:
        vpxor   %ymm0, %ymm0, %ymm0          /* accumulator A: 4 partial sums */
        vpxor   %ymm1, %ymm1, %ymm1          /* accumulator B: 4 partial sums */
        vpxor   %ymm6, %ymm6, %ymm6          /* scalar tail accumulator (lane 0 only) */

        cmpq    $8, %rdi                      /* n < 8 ? -> tails */
        jl      .Ltail4

        .p2align 4
.Lloop8:                                      /* 8 doubles per iteration (64 bytes) */
        vmovupd (%rsi), %ymm2                 /* x[i .. i+3] */
        vmovupd (%rdx), %ymm3                 /* y[i .. i+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4               /* x[i+4 .. i+7] */
        vmovupd 32(%rdx), %ymm5               /* y[i+4 .. i+7] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lloop8                       /* next iteration only if remain >= 8 */

.Ltail4:                                      /* at most 7 elements left: 4, then 2, then 1 */
        cmpq    $4, %rdi
        jl      .Ltail2
        vmovupd (%rsi), %ymm2                 /* x[k .. k+3] */
        vmovupd (%rdx), %ymm3                 /* y[k .. k+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Ltail2:                                      /* at most 3 elements left: 2, then 1 */
        cmpq    $2, %rdi
        jl      .Ltail1
        vmovupd (%rsi), %xmm2                 /* x[m .. m+1], 128-bit SSE2 form */
        vmovupd (%rdx), %xmm3                 /* y[m .. m+1] */
        vmulpd  %xmm3, %xmm2, %xmm2           /* [p0, p1] */
        vunpckhpd %xmm2, %xmm2, %xmm3         /* [p1, p1]  (VEX src semantics harmless) */
        vaddsd  %xmm3, %xmm2, %xmm2           /* p0 + p1   -> lane 0 of xmm2 */
        vaddsd  %xmm2, %xmm6, %xmm6           /* fold into scalar tail accumulator */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi

.Ltail1:                                      /* at most 1 element left */
        testq   %rdi, %rdi
        je      .Lreduce
        vmovsd  (%rsi), %xmm2                 /* x[n-1] */
        vmovsd  (%rdx), %xmm3                 /* y[n-1] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0           /* 8 block partials */
        vextractf128 $1, %ymm0, %xmm1         /* [a2, a3] */
        vaddpd  %xmm1, %xmm0, %xmm0           /* [a0+a2, a1+a3]; upper lanes unused now */
        vunpckhpd %xmm0, %xmm0, %xmm2         /* [a1+a3, a1+a3] */
        vaddsd  %xmm2, %xmm0, %xmm0           /* all 8-partial sum in lane 0 */
        vaddsd  %xmm6, %xmm0, %xmm0           /* plus 2/1-element tail sum */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
