/*
 * double nrm2(long n, const double *x)
 *
 *   s = 0.0;
 *   for (i = 0; i < n; i++) s += x[i] * x[i];
 *   return sqrt(s);
 *
 * System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
 * Uses SSE2/AVX/AVX2 (no AVX-512), calls no other function.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        testq   %rdi, %rdi              /* n <= 0  -> empty sum -> 0.0 */
        jle     .Lzero

        vxorpd  %ymm4, %ymm4, %ymm4     /* 4 independent partial sums */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator */

        movq    %rdi, %rcx              /* elements left */
        cmpq    $16, %rcx
        jb      .Lrest8

        .p2align 4
.Lloop16:                               /* 16 doubles per iteration */
        vmovupd (%rsi),      %ymm0
        vmovupd 32(%rsi),    %ymm1
        vmovupd 64(%rsi),    %ymm2
        vmovupd 96(%rsi),    %ymm3
        addq    $128, %rsi
        vmulpd  %ymm0, %ymm0, %ymm0     /* x*x, rounded like the C code */
        vmulpd  %ymm1, %ymm1, %ymm1
        vmulpd  %ymm2, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

.Lrest8:
        cmpq    $8, %rcx
        jb      .Lrest4
        vmovupd (%rsi),      %ymm0
        vmovupd 32(%rsi),    %ymm1
        addq    $64, %rsi
        vmulpd  %ymm0, %ymm0, %ymm0
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        subq    $8, %rcx

.Lrest4:
        cmpq    $4, %rcx
        jb      .Lrest1
        vmovupd (%rsi),      %ymm0
        addq    $32, %rsi
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        subq    $4, %rcx

.Lrest1:
        testq   %rcx, %rcx
        jz      .Lsum
        .p2align 4
.Lrest1_loop:                           /* remaining 1..3 elements */
        vmovsd  (%rsi),      %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm8, %xmm8
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lrest1_loop

.Lsum:
        vaddpd  %ymm5, %ymm4, %ymm4     /* 8 partial sums */
        vaddpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vpermpd $0x4e, %ymm4, %ymm5     /* exchange 128-bit halves (AVX2) */
        vaddpd  %ymm5, %ymm4, %ymm4     /* 4 partial sums */
        vpermilpd $0x1, %ymm4, %ymm5    /* exchange 64-bit elements */
        vaddpd  %xmm5, %xmm4, %xmm4     /* low double = full sum   */
        vaddsd  %xmm8, %xmm4, %xmm4     /* plus scalar tail        */
        vsqrtsd %xmm4, %xmm4, %xmm0
        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0     /* sqrt(0.0) == 0.0 */
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
