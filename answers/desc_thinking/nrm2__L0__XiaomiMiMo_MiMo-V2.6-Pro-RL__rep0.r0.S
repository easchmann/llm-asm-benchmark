/*
 * double nrm2(long n, const double *x);
 *
 * Computes:  sqrt( sum_{i=0}^{n-1} x[i] * x[i] )
 *
 * System V AMD64 ABI:
 *      n    -> %rdi
 *      x    -> %rsi
 *      ret  -> %xmm0
 *
 * No external calls are made; the square root is taken with vsqrtsd.
 * Uses AVX (256-bit vector) instructions plus scalar SSE2-style ops.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* Four 4-double accumulators, initialized to +0.0            */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3

        movq    %rdi, %rdx              /* %rdx = number of elements left */
        movq    %rdi, %rcx
        shrq    $4, %rcx                /* %rcx = n / 16                  */
        jz      .Ltail16

        .p2align 4
.Lloop16:                               /* process 16 doubles per pass    */
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        decq    %rcx
        jnz     .Lloop16

.Ltail16:
        andq    $15, %rdx               /* 0..15 elements left            */
        cmpq    $4, %rdx
        jb      .Ltail1

        .p2align 4
.Lloop4:                                /* process 4 doubles per pass     */
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lloop4

.Ltail1:                                /* 0..3 elements left (scalar)    */
        vpxor   %xmm8, %xmm8, %xmm8     /* scalar tail accumulator        */
        testq   %rdx, %rdx
        jz      .Lreduce

        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        decq    %rdx
        jz      .Lreduce

        vmovsd  8(%rsi), %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8
        decq    %rdx
        jz      .Lreduce

        vmovsd  16(%rsi), %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm8, %xmm8

.Lreduce:                               /* horizontal sum of the 16 lanes */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1          */
        vaddpd  %xmm1, %xmm0, %xmm0     /* two doubles left in xmm0       */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = high double             */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = full vector sum         */

        vaddsd  %xmm8, %xmm0, %xmm0     /* add the scalar tail sum        */

        vsqrtsd %xmm0, %xmm0, %xmm0     /* return sqrt(s)                 */
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
