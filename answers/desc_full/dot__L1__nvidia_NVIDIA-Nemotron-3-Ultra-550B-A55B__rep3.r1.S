.section .text
.globl dot
.type dot, @function
.p2align 4
dot:
    # Zero four vector accumulators (ymm0-ymm3)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    testq   %rdi, %rdi          # n <= 0 (spec says n>=1, but be safe)
    jle     .Lhorizontal_sum

    # Main loop: process 16 elements (4 YMM vectors) per iteration
    movq    %rdi, %rcx
    shrq    $4, %rcx            # rcx = n / 16
    jz      .Lremainder_scalar

.p2align 4
.Lmain_loop:
    # Load 4 doubles from x and y (32 bytes each) for four consecutive chunks
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0   # ymm0 += x[i..i+3] * y[i..i+3]

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1   # ymm1 += x[i+4..i+7] * y[i+4..i+7]

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm2   # ymm2 += x[i+8..i+11] * y[i+8..i+11]

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3   # ymm3 += x[i+12..i+15] * y[i+12..i+15]

    addq    $128, %rsi         # Advance pointers by 16 * 8 = 128 bytes
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lmain_loop

.Lremainder_scalar:
    andq    $15, %rdi          # rdi = n % 16
    jz      .Lhorizontal_sum   # No remainder, go sum vectors

    # Horizontally sum the four vector accumulators into xmm0 (scalar)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits (elements 2,3)
    vaddpd       %xmm1, %xmm0, %xmm0 # Add to low 128 bits -> [0+2, 1+3]
    vhaddpd      %xmm0, %xmm0, %xmm0 # Horizontal add -> [sum, sum]
    # Now xmm0 holds the sum of the main loop (low 64 bits)

    # Scalar remainder loop (1-15 elements)
.p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop
    ret

.Lhorizontal_sum:
    # Sum the 4 vector accumulators (ymm0..ymm3) into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Result is in xmm0 (low 64 bits), per System V ABI
    ret

.size dot, .-dot
