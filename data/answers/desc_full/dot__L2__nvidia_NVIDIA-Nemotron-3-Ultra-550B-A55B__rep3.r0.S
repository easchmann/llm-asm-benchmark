.section .text
.globl dot
.type dot, @function
dot:
    # double dot(long n, const double *x, const double *y)
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    # Zero four YMM accumulators to allow instruction-level parallelism
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Process 16 elements (4 YMM vectors) per loop iteration
    cmpq    $16, %rdi
    jl      .Lremainder_16

.Lloop16:
    # Load and multiply 4 vectors (16 doubles)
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

    addq    $128, %rsi          # Advance pointers by 16 * 8 bytes
    addq    $128, %rdx
    subq    $16, %rdi           # Decrement count
    cmpq    $16, %rdi
    jge     .Lloop16

    # Combine the 4 partial sum vectors into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

.Lremainder_16:
    # Handle remainder of 4 elements (1 YMM vector)
    cmpq    $4, %rdi
    jl      .Lremainder_4
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

.Lremainder_4:
    # Handle remainder of 2 elements (1 XMM vector)
    cmpq    $2, %rdi
    jl      .Lremainder_2
    vmovupd (%rsi), %xmm1       # Load 2 doubles, zeroes upper 128 bits of ymm1
    vmovupd (%rdx), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1 # Multiply, upper 128 bits of ymm1 remain zero
    vaddpd  %ymm1, %ymm0, %ymm0 # Add to accumulator (VEX.256 adds zeros to upper half)
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi

.Lremainder_2:
    # Handle remainder of 1 element (scalar)
    cmpq    $1, %rdi
    jl      .Lhorizontal_sum
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0 # Add to low 64 bits of ymm0

.Lhorizontal_sum:
    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    # 1. Add high 128 bits (lanes 2,3) to low 128 bits (lanes 0,1)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    # 2. Horizontal add within the low 128 bits: xmm0[0] += xmm0[1]
    vhaddpd      %xmm0, %xmm0, %xmm0
    # Result is in the low 64 bits of xmm0
    ret

.size dot, .-dot
