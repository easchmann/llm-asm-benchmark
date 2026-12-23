/* 
 * double nrm2(long n, const double *x)
 * Compute Euclidean norm ||x||_2 = sqrt(sum(x[i]^2))
 * x86-64 AVX2 implementation, System V ABI
 */

.text
.globl  nrm2
.type   nrm2, @function
.align  32

nrm2:
    /* Arguments:
     *   rdi = n (length, >= 1)
     *   rsi = x (pointer to double array)
     * Return: xmm0 = sqrt(sum(x[i]^2))
     */

    /* rcx = n / 16 (number of 16-element chunks) */
    mov     %rdi, %rcx
    shr     $4, %rcx

    /* rdx = n % 16 (remainder elements) */
    mov     %rdi, %rdx
    and     $15, %rdx

    /* Initialize four 256-bit accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Main vector loop: process 16 elements (4 YMM vectors) per iteration */
    test    %rcx, %rcx
    jz      .Lreduce

.align 16
.Lloop:
    /* Load four unaligned 256-bit vectors */
    vmovupd (%rsi),          %ymm4
    vmovupd 32(%rsi),        %ymm5
    vmovupd 64(%rsi),        %ymm6
    vmovupd 96(%rsi),        %ymm7

    /* Square each vector */
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    /* Accumulate into the four partial sums */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    /* Advance pointer by 16 * 8 = 128 bytes */
    add     $128, %rsi

    dec     %rcx
    jnz     .Lloop

/* Combine the four accumulators into ymm0 */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

/* Horizontal reduction of ymm0 to a scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1      /* high 128 bits -> xmm1 */
    vaddpd       %xmm1, %xmm0, %xmm0   /* add low + high */
    vhaddpd      %xmm0, %xmm0, %xmm0   /* hadd: xmm0[0]+xmm0[1], xmm0[2]+xmm0[3] */
    vhaddpd      %xmm0, %xmm0, %xmm0   /* hadd again: total sum in xmm0[0] */

/* Process remainder elements (0-15) with scalar code */
    test    %rdx, %rdx
    jz      .Lsqrt

.align 16
.Lrem:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    dec     %rdx
    jnz     .Lrem

/* Final square root */
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
