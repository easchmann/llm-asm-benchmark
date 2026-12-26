.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = x (const double*)
    #   %rdx = y (const double*)
    # Return:
    #   %xmm0 = dot product (double)

    # Check if n < 4 to skip vector loop
    cmpq    $3, %rdi
    jbe     .L_scalar_only

    # Vectorized loop (AVX2): process 4 doubles per iteration
    vxorpd  %ymm0, %ymm0, %ymm0       # Clear accumulator (ymm0)
    movq    %rdi, %rcx                # Copy n to counter
    shrq    $2, %rcx                  # rcx = n / 4 (iteration count)
    testq   %rcx, %rcx
    jz      .L_horizontal_sum         # Should not happen if n>=4, but safe guard

.L_vector_loop:
    vmovupd (%rsi), %ymm1             # Load 4 doubles from x
    vmovupd (%rdx), %ymm2             # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1       # Multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0       # Accumulate
    addq    $32, %rsi                 # Advance x pointer (4 * 8 bytes)
    addq    $32, %rdx                 # Advance y pointer
    decq    %rcx
    jnz     .L_vector_loop

.L_horizontal_sum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # Horizontal add pairs (xmm0[0]+xmm0[1], xmm0[2]+xmm0[3])
    vhaddpd %xmm0, %xmm0, %xmm0       # Horizontal add again -> sum in low 64 bits

    # Handle remaining elements (n % 4)
    movq    %rdi, %rcx
    andq    $3, %rcx                  # rcx = n % 4
    testq   %rcx, %rcx
    jz      .L_done

.L_scalar_cleanup:
    movsd   (%rsi), %xmm1             # Load x[i]
    movsd   (%rdx), %xmm2             # Load y[i]
    mulsd   %xmm2, %xmm1              # x[i] * y[i]
    addsd   %xmm1, %xmm0              # Accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_cleanup

.L_done:
    ret

# Scalar fallback for n <= 3
.L_scalar_only:
    vxorpd  %xmm0, %xmm0, %xmm0       # Clear accumulator
    testq   %rdi, %rdi
    jz      .L_done                   # n == 0 (though spec says n >= 1)
    movq    %rdi, %rcx

.L_scalar_loop:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_loop
    ret

.size dot, .-dot
