.file "dot.S"
.text
.globl dot
.type dot, @function
.align 16
dot:
    /* 
     * System V AMD64 ABI calling convention:
     * rdi = n (long)
     * rsi = x (const double*)
     * rdx = y (const double*)
     * Return value in xmm0 (double)
     */

    /* Save n for remainder handling */
    movq    %rdi, %r8           /* r8 = n */

    /* Zero 4 YMM accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Calculate vector loop count (n / 16) and remainder (n % 16) */
    movq    %rdi, %rcx
    shrq    $4, %rcx            /* rcx = n / 16 (16 doubles per iteration) */
    andq    $15, %r8            /* r8 = n % 16 */

    /* Main vector loop: process 16 doubles (4 YMM registers) per iteration */
    testq   %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    /* Accumulator 0 */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Accumulator 1 */
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Accumulator 2 */
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* Accumulator 3 */
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi          /* Advance pointers by 16 * 8 bytes */
    addq    $128, %rdx
    decq    %rcx
    jne     .Lvector_loop

    /* Horizontal reduction of the 4 YMM accumulators into YMM0 */
.Lreduce_accumulators:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Horizontal sum within YMM0 (4 lanes) -> XMM0[0] */
    vextractf128 $1, %ymm0, %xmm1   /* Extract high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* Add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* Horizontal add pairs */
    vhaddpd %xmm0, %xmm0, %xmm0     /* Horizontal add final pair */
    /* Result now in low 64 bits of xmm0 */

.Lremainder:
    /* Scalar cleanup for remaining 0-15 elements */
    testq   %r8, %r8
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lscalar_loop

.Lreturn:
    vzeroupper          /* Avoid AVX-SSE transition penalty in caller */
    ret

.size dot, .-dot
