/*
 * double dot(long n, const double *x, const double *y)
 *
 * Sum of x[i] * y[i] for i = 0 .. n-1.
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * Uses AVX2 (no AVX-512, no FMA): 8 doubles per iteration in the main
 * loop, with 4/2/1-wide tails accumulated in separate registers so that
 * narrower VEX forms never clobber wider accumulators.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* scalar/vector accumulators */
        vxorpd  %ymm0, %ymm0, %ymm0      /* acc A : 4 lanes */
        vxorpd  %ymm1, %ymm1, %ymm1      /* acc B : 4 lanes */
        vxorpd  %ymm7, %ymm7, %ymm7      /* acc C : 2 lanes (tail of 2) */
        vxorpd  %xmm6, %xmm6, %xmm6      /* acc D : 1 lane  (tail of 1) */

        /* split n into multiple-of-8 part (rcx) and remainder (< 8) in %rdi */
        movq    %rdi, %rcx
        andq    $-8, %rcx
        leaq    (%rsi,%rcx,8), %r8       /* end pointer of the main walk */
        subq    %rcx, %rdi               /* %rdi = remainder (0..7)      */

        .p2align 4
.Lmain:                                 /* 8 elements per iteration        */
        cmpq    %r8, %rsi
        jae     .Ltail
        vmovupd (%rsi), %ymm2            /* x[i..i+3]                       */
        vmovupd 32(%rsi), %ymm3          /* x[i+4..i+7]                     */
        vmovupd (%rdx), %ymm4            /* y[i..i+3]                       */
        vmovupd 32(%rdx), %ymm5          /* y[i+4..i+7]                     */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        jmp     .Lmain

.Ltail:
        testq   %rdi, %rdi
        jz      .Lreduce

        movq    %rdi, %r9
        andq    $4, %r9
        je      .Ltail2
        vmovupd (%rsi), %ymm2            /* 4 remaining elements            */
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0      /* wide (32-byte) ops: ymm0 safe   */
        addq    $32, %rsi
        addq    $32, %rdx

.Ltail2:
        movq    %rdi, %r9
        andq    $2, %r9
        je      .Ltail1
        vmovupd (%rsi), %xmm2            /* 2 remaining elements            */
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm7, %xmm7      /* 2-lane accumulator (packed)    */
        addq    $16, %rsi
        addq    $16, %rdx

.Ltail1:
        testq   $1, %rdi
        je      .Lreduce
        vmovsd  (%rsi), %xmm2            /* last element                    */
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6      /* scalar accumulator (low lane)   */

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0      /* low 64 bits = full 8-wide sum   */

        vshufpd $1, %xmm7, %xmm7, %xmm3
        vaddpd  %xmm3, %xmm7, %xmm7      /* low 64 bits = 2-wide sum        */
        vaddsd  %xmm7, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
