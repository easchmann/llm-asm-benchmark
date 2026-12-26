.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   RDI = n (long)
    #   RSI = x (const double *)
    #   RDX = y (const double *)
    # Return: XMM0 = dot product (double)

    # Compute vector loop count: n / 16
    movq    %rdi, %r8
    shrq    $4, %r8

    # Initialize four YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    testq   %r8, %r8
    jz      .Lremainder_setup

.Lvector_loop:
    # Load 4 YMM vectors (16 doubles) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    # Load 4 YMM vectors (16 doubles) from y
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # Multiply x * y into temporaries
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    # Accumulate into sums
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # Advance pointers by 16 doubles = 128 bytes
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %r8
    jnz     .Lvector_loop

.Lremainder_setup:
    # Horizontal reduction of the four YMM accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Reduce YMM0 (4 doubles) to XMM0 (2 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Horizontal add to scalar in low 64 bits of XMM0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder loop for n % 16 elements
    movq    %rdi, %rcx
    andq    $15, %rcx
    testq   %rcx, %rcx
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
