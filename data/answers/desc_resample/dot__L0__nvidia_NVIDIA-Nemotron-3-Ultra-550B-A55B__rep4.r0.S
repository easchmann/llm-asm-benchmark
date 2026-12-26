.globl dot
.type dot, @function
dot:
    /* System V AMD64 ABI:
     *   n   -> %rdi (long)
     *   x   -> %rsi (const double*)
     *   y   -> %rdx (const double*)
     *   return -> %xmm0 (double)
     */

    cmpq    $16, %rdi
    jl      .L_scalar

    /* Main vector loop: process 16 doubles (4 YMM registers) per iteration */
    movq    %rdi, %rcx
    shrq    $4, %rcx            /* rcx = n / 16 */

    vxorpd  %ymm0, %ymm0, %ymm0 /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1 /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2 /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3 /* acc3 */

.L_vec_loop:
    /* Load 4 vectors from x and y */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    /* Multiply */
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    /* Accumulate */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi          /* 16 * 8 bytes */
    addq    $128, %rdx
    decq    %rcx
    jnz     .L_vec_loop

    /* Combine 4 YMM accumulators into one */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* Reduce YMM0 (4 doubles) to XMM0 scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Handle remainder (n % 16) */
    andq    $15, %rdi
    jz      .L_done

.L_scalar_remainder:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_remainder

.L_done:
    ret

/* Scalar fallback for n < 16 */
.L_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rcx
    testq   %rcx, %rcx
    jz      .L_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_loop
    ret

.size dot, .-dot
