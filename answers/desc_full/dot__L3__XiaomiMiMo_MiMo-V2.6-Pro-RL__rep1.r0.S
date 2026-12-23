/* double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y  ->  xmm0 = sum(i = 0..n-1) x[i] * y[i]
 *
 * System V AMD64 ABI, GNU assembler (AT&T syntax).
 * SIMD: x86-64 SSE2 / AVX (256-bit packed doubles), no AVX-512.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* vector accumulators (4 lanes each) and a scalar tail accumulator */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8

        movq    %rdi, %rcx          /* n                       */
        andq    $15, %rdi           /* tail count  = n % 16    */
        shrq    $4, %rcx            /* block count = n / 16    */

        testq   %rcx, %rcx
        jz      .Ltail4

        .p2align 4
.Lloop16:                           /* 16 doubles per iteration */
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

.Ltail4:                            /* 4 doubles per iteration  */
        cmpq    $4, %rdi
        jb      .Ltail1
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .Ltail4

.Ltail1:                            /* remaining 0..3 elements  */
        testq   %rdi, %rdi
        jz      .Lreduce
        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop1

.Lreduce:                           /* horizontal reduction     */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* [lw2, lw3]            */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [0+2, 1+3]            */
        vpermilpd $1, %xmm0, %xmm1      /* shuffle the high half */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0     /* add scalar tail sum   */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
