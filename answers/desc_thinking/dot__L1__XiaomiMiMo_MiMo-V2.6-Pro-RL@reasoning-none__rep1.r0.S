    .text
    .globl dot
    .type dot, @function
dot:
    /* System V AMD64 calling convention:
       rdi = n
       rsi = const double *x
       rdx = const double *y
       Returns double in xmm0.
    */

    /* If n == 0, return 0.0 */
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Initialize 4 accumulators to 0.0 */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    movq    %rdi, %rcx          /* rcx = remaining count */

    /* Main loop: process 16 doubles at a time (4 x 256-bit chunks)
       to maximize throughput and hide latency. */
.Lloop_16:
    cmpq    $16, %rcx
    jl      .Lremainder

    /* Chunk 0 */
    vmovupd  0(%rsi), %ymm0
    vmovupd  0(%rdx), %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm4   /* acc0 += x[0..3] * y[0..3] */

    /* Chunk 1 */
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%rdx), %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm5   /* acc1 += x[4..7] * y[4..7] */

    /* Chunk 2 */
    vmovupd 64(%rsi), %ymm0
    vmovupd 64(%rdx), %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm6   /* acc2 += x[8..11] * y[8..11] */

    /* Chunk 3 */
    vmovupd 96(%rsi), %ymm0
    vmovupd 96(%rdx), %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm7   /* acc3 += x[12..15] * y[12..15] */

    /* Advance pointers */
    addq    $128, %rsi
    addq    $128, %rdx

    /* Decrement counter */
    subq    $16, %rcx

    jmp     .Lloop_16

.Lremainder:
    /* Process 4 doubles at a time */
.Lloop_4:
    cmpq    $4, %rcx
    jl      .Lremainder_1

    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm4

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx

    /* Note: we can just fall through or jump back. 
       Given the small overhead, jump back is fine. */
    jmp     .Lloop_4

.Lremainder_1:
    /* Process remaining 1-3 doubles using scalar or 128-bit SIMD */
    testq   %rcx, %rcx
    jz      .Lreduce

.Lloop_1:
    movsd   (%rsi), %xmm0
    movsd   (%rdx), %xmm1
    vfmadd231sd %xmm1, %xmm0, %ymm4   /* Accumulates into lane 0 of ymm4? 
                                         Actually vfmadd231sd works on xmm scalar forms. */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop_1

.Lreduce:
    /* Sum accumulators: ymm4 + ymm5 + ymm6 + ymm7 */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    /* Horizontal sum of ymm4 */
    /* High 128 bits to Low 128 bits */
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4   /* Now xmm4 has 2 doubling sums */

    /* High 64 bits to Low 64 bits */
    vunpckhpd %xmm4, %xmm4, %xmm2  /* Move high double to low position */
    vaddsd  %xmm2, %xmm4, %xmm0    /* Final sum in xmm0 */

    /* Zero upper bits of zmm/ymm/YMM0 to avoid state transition penalties later 
       (optional, but good hygiene) */
    vzeroupper

    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
