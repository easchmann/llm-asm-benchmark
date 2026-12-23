.section .text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    # double nrm2(long n, const double *x)
    # rdi = n (count)
    # rsi = x (pointer)
    # Returns double in xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Initialize 4 YMM accumulators to zero (AVX2)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main vector loop: process 16 doubles (4 YMM registers) per iteration
    movq    %rdi, %rcx
    shrq    $4, %rcx              # rcx = n / 16
    jz      .Lremainder_setup

    .align 16
.Lvector_loop:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi            # Advance pointer by 16 doubles
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder_setup:
    # Handle remaining elements (n % 16)
    movq    %rdi, %rcx
    andq    $15, %rcx             # rcx = n % 16

    # Reduce 4 YMM accumulators into YMM0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    testq   %rcx, %rcx
    jz      .Lhsum_ymm0

    # Horizontal sum YMM0 -> XMM0 (sum of 4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0  # xmm0[0] = sum

    # Scalar remainder loop
    .align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

    jmp     .Lsqrt

.Lhsum_ymm0:
    # No remainder: Horizontal sum YMM0 -> XMM0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0  # xmm0[0] = sum

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
