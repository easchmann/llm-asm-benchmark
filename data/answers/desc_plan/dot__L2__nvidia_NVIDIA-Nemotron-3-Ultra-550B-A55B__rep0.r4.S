.section .text
.globl dot
.type dot, @function
dot:
    # Zero vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    # Compute loop counts
    # RCX = n / 16 (unrolled iterations)
    movq    %rdi, %rcx
    shrq    $4, %rcx

    # R8 = (n / 4) % 4 (vector remainder iterations)
    movq    %rdi, %r8
    shrq    $2, %r8
    andq    $3, %r8

    # R9 = n % 4 (scalar remainder iterations)
    movq    %rdi, %r9
    andq    $3, %r9

    # Main unrolled loop: 16 doubles (4 YMM vectors) per iteration
    testq   %rcx, %rcx
    jz      .Lvector_remainder

.Lunrolled_loop:
    # Vector 0
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1

    # Vector 1
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Vector 2
    vmovupd 64(%rsi), %ymm0
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    # Vector 3
    vmovupd 96(%rsi), %ymm0
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lunrolled_loop

# Combine the four unrolled accumulators into YMM1
.Lvector_remainder:
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1

    # Vector remainder loop: 4 doubles (1 YMM vector) per iteration
    testq   %r8, %r8
    jz      .Lscalar_remainder

.Lvector_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r8
    jnz     .Lvector_loop

# Scalar remainder loop: 1 double per iteration
.Lscalar_remainder:
    testq   %r9, %r9
    jz      .Lhorizontal_reduce

    # Zero scalar remainder accumulator (XMM5)
    vxorpd  %xmm5, %xmm5, %xmm5

.Lscalar_loop:
    movsd   (%rsi), %xmm3
    mulsd   (%rdx), %xmm3
    addsd   %xmm3, %xmm5

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Lscalar_loop

# Horizontal reduction of YMM1 (4 doubles) to scalar in XMM1
.Lhorizontal_reduce:
    vextractf128 $1, %ymm1, %xmm3     # High 128 bits -> XMM3
    vaddpd       %xmm3, %xmm1, %xmm1  # Add high to low (XMM1 holds low 128 of YMM1)
    vmovhlps     %xmm1, %xmm1, %xmm3  # High 64 bits of XMM1 -> XMM3[63:0]
    vaddsd       %xmm3, %xmm1, %xmm1  # Sum the two 64-bit parts in XMM1

# Final accumulation in XMM0
    vxorpd  %xmm0, %xmm0, %xmm0       # Zero final result register
    addsd   %xmm1, %xmm0              # Add vector sum
    addsd   %xmm5, %xmm0              # Add scalar remainder

    ret

.size dot, .-dot
