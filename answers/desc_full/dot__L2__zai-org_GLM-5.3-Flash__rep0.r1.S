/* double dot(long n, const double *x, const double *y)
   System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0 */

    .text
    .globl dot
    .type dot, @function
dot:
    /* zero accumulators: ymm0..ymm3 for the 4-way vector unroll,
       ymm6 for the 4-double tail, ymm7 for the scalar tail */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    /* main loop: consume 16 doubles (4 x 32 bytes) per iteration */
.Lloop16:
    cmpq    $16, %rdi
    jb      .Ltail8_check
    vmovupd 0(%rsi),   %ymm4
    vmovupd 32(%rsi),  %ymm5
    vmovupd 64(%rsi),  %ymm8
    vmovupd 96(%rsi),  %ymm9
    vmulpd  0(%rdx),   %ymm4,  %ymm4
    vmulpd  32(%rdx),  %ymm5,  %ymm5
    vmulpd  64(%rdx),  %ymm8,  %ymm8
    vmulpd  96(%rdx),  %ymm9,  %ymm9
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    jmp     .Lloop16

    /* remaining 8 doubles: ymm = 4 doubles, advance 64 bytes */
.Ltail8_check:
    cmpq    $8, %rdi
    jb      .Ltail4_check
    vmovupd 0(%rsi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi

    /* remaining 4 doubles: ymm = 4 doubles, advance 32 bytes */
.Ltail4_check:
    cmpq    $4, %rdi
    jb      .Lscalar
    vmovupd 0(%rsi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

    /* scalar loop for the final 1..3 doubles */
.Lscalar:
    testq   %rdi, %rdi
    jz      .Lreduce
.Lscalar_loop:
    vmovsd  0(%rsi), %xmm4
    vmulsd  0(%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jnz     .Lscalar_loop

    /* reduce the four vector accumulators */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* add the 4-double tail accumulator */
    vaddpd  %xmm6, %xmm0, %xmm0
    /* add the scalar tail sum (low lane of xmm7) */
    vaddsd  %xmm7, %xmm0, %xmm0
    /* horizontal sum of the two doubles in xmm0 */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vzeroupper
    ret
.Lend_dot:
    .size dot, .Lend_dot-dot
