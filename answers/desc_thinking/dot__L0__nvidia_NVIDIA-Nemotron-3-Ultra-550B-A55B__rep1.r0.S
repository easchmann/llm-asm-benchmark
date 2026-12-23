.section .text
.globl dot
.type dot, @function
.align 16
dot:
    // Arguments:
    //   rdi = n (long)
    //   rsi = x (const double*)
    //   rdx = y (const double*)
    // Return:
    //   xmm0 = dot product (double)

    testq   %rdi, %rdi
    jle     .Lzero_return

    // rcx = n / 16 (main loop iterations)
    // rax = n % 16 (remainder count)
    movq    %rdi, %rcx
    shrq    $4, %rcx
    movq    %rdi, %rax
    andq    $15, %rax

    // Zero 4 YMM accumulators (16 doubles total per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    testq   %rcx, %rcx
    jz      .Lreduce_accumulators

.Lvector_loop:
    // Load 16 doubles from x (4 YMM registers)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    // Load 16 doubles from y (4 YMM registers)
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    // Multiply packed doubles
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    // Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    // Advance pointers by 16 * 8 = 128 bytes
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %rcx
    jne     .Lvector_loop

.Lreduce_accumulators:
    // Reduce 4 YMM accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    // Reduce ymm0 (4 doubles) to xmm0 (2 doubles)
    vextractf128 $1, %ymm0, %xmm1   // High 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     // xmm0 = low2 + high2

    // Process remainder elements (0-15)
    testq   %rax, %rax
    jz      .Lhadd_final

    movq    %rax, %rcx              // Remainder counter

.Lscalar_loop:
    // Load scalar doubles, multiply, accumulate to low 64 bits of xmm0
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

.Lhadd_final:
    // Horizontal add of the two doubles in xmm0 -> result in xmm0[0]
    vhaddpd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

.Lzero_return:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
