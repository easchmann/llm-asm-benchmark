.section .text
.globl dot
.type dot, @function
.align 16
dot:
    /* 
     * System V AMD64 ABI calling convention:
     *   rdi = n (long)
     *   rsi = x (const double*)
     *   rdx = y (const double*)
     * Return: xmm0 = double
     */

    /* Save original n in rcx for remainder calculation */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $4, %rcx              /* rcx = n / 16 (number of 16-element chunks) */
    and     $15, %rdi             /* rdi = n % 16 (remainder count) */

    /* Zero accumulator register xmm0 (return value) */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Check if vector loop is needed */
    test    %rcx, %rcx
    jz      .L_scalar_loop        /* If n < 16, skip vector loop */

    /* Zero 4 YMM accumulators (ymm0-ymm3) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

.align 16
.L_vector_loop:
    /* Load 4 vectors (16 doubles) from x and y */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    /* Advance pointers by 16 * 8 = 128 bytes */
    add     $128, %rsi
    add     $128, %rdx

    dec     %rcx
    jnz     .L_vector_loop

    /* Horizontal reduction of 4 YMM accumulators -> XMM0 */
    vaddpd  %ymm1, %ymm0, %ymm0   /* ymm0 += ymm1 */
    vaddpd  %ymm3, %ymm2, %ymm2   /* ymm2 += ymm3 */
    vaddpd  %ymm2, %ymm0, %ymm0   /* ymm0 += ymm2 (now holds 4 partial sums) */

    /* Reduce YMM0 (4 doubles) to XMM0 (1 double) */
    vextractf128 $1, %ymm0, %xmm1  /* Extract high 128 bits (lanes 2,3) to xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0    /* Add high lanes to low lanes (lanes 0,1) */
    vhaddpd %xmm0, %xmm0, %xmm0    /* Horizontal add: xmm0[0] += xmm0[1] */

.L_scalar_loop:
    /* Process remaining elements (0-15) */
    test    %rdi, %rdi
    jz      .L_done

    /* xmm0 currently holds the vector sum (or 0 if vector loop skipped) */
    /* Use xmm1 for temporary product */
.L_scalar_iter:
    vmovsd  (%rsi), %xmm1          /* Load x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1   /* Multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0    /* Accumulate */

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_iter

.L_done:
    ret

.size dot, .-dot
