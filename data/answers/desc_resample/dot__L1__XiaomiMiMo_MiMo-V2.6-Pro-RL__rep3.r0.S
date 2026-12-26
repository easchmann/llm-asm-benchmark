/* dot: double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0
 *
 * Strategy: 4 x 256-bit accumulators over blocks of 16 doubles, then a
 * remainder path for 8 / 4 / 2 / 1 elements (n >= 1 guaranteed).
 * Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* zero the four 256-bit accumulators */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx
        shrq    $4, %rcx                /* number of full 16-element blocks */
        jz      .Ltail8

        .p2align 4
.Lloop16:
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7

        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm5, %ymm5
        vmulpd  64(%rdx), %ymm6, %ymm6
        vmulpd  96(%rdx), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jnz     .Lloop16

        /* ---- remainder: n = 16*q + (8|4|2|1 parts) ---- */
.Ltail8:
        testb   $8, %dil
        jz      .Ltail4
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx

.Ltail4:
        testb   $4, %dil
        jz      .Ltail2
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx

.Ltail2:
        testb   $2, %dil
        jz      .Ltail1
        vmovupd (%rsi), %xmm4           /* 2 doubles */
        vmulpd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm4, %xmm4, %xmm5   /* lane 1 */
        vaddsd  %xmm5, %xmm1, %xmm1
        addq    $16, %rsi
        addq    $16, %rdx

.Ltail1:
        testb   $1, %dil
        jz      .Lreduce
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        /* ---- horizontal reduction of the accumulators ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 partial sums */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* final scalar result */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
