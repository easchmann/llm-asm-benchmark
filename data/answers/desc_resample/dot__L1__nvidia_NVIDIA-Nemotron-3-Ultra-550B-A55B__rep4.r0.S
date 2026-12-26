.section .text
.globl dot
.type dot, @function

dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return value in xmm0

    mov     rbx, rdi            # Save n in rbx
    test    rbx, rbx
    jle     .Lreturn_zero       # n <= 0 (though spec says n>=1)

    # Initialize four YMM accumulators to zero
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    mov     rcx, rbx
    shr     rcx, 4              # rcx = n / 16 (number of 16-double chunks)
    jz      .Lremainder_loop    # If n < 16, skip vector loop

.Lvector_loop:
    # Process 16 doubles (4 YMM registers) per iteration
    vmovupd ymm4, [rsi]         # Load x[0..3]
    vmovupd ymm5, [rdx]         # Load y[0..3]
    vmulpd  ymm4, ymm4, ymm5    # Multiply
    vaddpd  ymm0, ymm0, ymm4    # Accumulate

    vmovupd ymm4, [rsi + 32]    # Load x[4..7]
    vmovupd ymm5, [rdx + 32]    # Load y[4..7]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm1, ymm1, ymm4

    vmovupd ymm4, [rsi + 64]    # Load x[8..11]
    vmovupd ymm5, [rdx + 64]    # Load y[8..11]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm4

    vmovupd ymm4, [rsi + 96]    # Load x[12..15]
    vmovupd ymm5, [rdx + 96]    # Load y[12..15]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm4

    add     rsi, 128            # Advance pointers by 16 doubles (128 bytes)
    add     rdx, 128
    dec     rcx
    jnz     .Lvector_loop

.Lremainder_loop:
    # Handle remaining elements (n % 16)
    mov     rcx, rbx
    and     rcx, 15             # rcx = n % 16
    jz      .Lreduce            # No remainder

    # Scalar accumulation for remainder
    vxorpd  xmm4, xmm4, xmm4    # Scalar accumulator (low 64 bits of xmm4)

.Lscalar_loop:
    vmovsd  xmm5, [rsi]         # Load x[i]
    vmovsd  xmm6, [rdx]         # Load y[i]
    vmulsd  xmm5, xmm5, xmm6    # Multiply
    vaddsd  xmm4, xmm4, xmm5    # Accumulate
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_loop

    # Add scalar remainder to first vector accumulator
    vaddsd  xmm0, xmm0, xmm4

.Lreduce:
    # Reduce four YMM accumulators to a single scalar in xmm0
    vaddpd  ymm0, ymm0, ymm1    # ymm0 += ymm1
    vaddpd  ymm2, ymm2, ymm3    # ymm2 += ymm3
    vaddpd  ymm0, ymm0, ymm2    # ymm0 += ymm2 (now ymm0 holds 4 partial sums)

    # Horizontal sum of the 4 doubles in ymm0
    vextractf128 xmm1, ymm0, 1  # Extract high 128 bits
    vaddpd  xmm0, xmm0, xmm1    # Add low and high halves (xmm0 has 2 sums)
    vhaddpd xmm0, xmm0, xmm0    # Horizontal add: xmm0[0] = sum of the two
    ret                         # Result in xmm0[0]

.Lreturn_zero:
    vxorpd  xmm0, xmm0, xmm0
    ret

.size dot, .-dot
