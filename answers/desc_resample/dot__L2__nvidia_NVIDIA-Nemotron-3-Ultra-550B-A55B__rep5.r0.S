.text
.globl dot
.type dot, @function
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    #
    # Return:
    # xmm0 = dot product (double)

    # Compute vector iteration count (n / 4) and scalar remainder (n % 4)
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (number of AVX iterations)
    andq    $3, %rdi              # rdi = n % 4 (number of scalar iterations)

    # Zero accumulators
    vxorpd  %ymm1, %ymm1, %ymm1   # Vector accumulator (4 doubles)
    vxorpd  %xmm0, %xmm0, %xmm0   # Scalar accumulator (1 double)

    # Main vectorized loop (processes 4 doubles per iteration)
    testq   %rcx, %rcx
    jz      .L_scalar_loop        # Skip if n < 4

.L_vector_loop:
    vmovupd (%rsi), %ymm0         # Load 4 doubles from x
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y
    vmulpd  %ymm2, %ymm0, %ymm0   # Multiply x * y
    vaddpd  %ymm0, %ymm1, %ymm1   # Accumulate into ymm1
    addq    $32, %rsi             # Advance x pointer (4 * 8 bytes)
    addq    $32, %rdx             # Advance y pointer
    decq    %rcx
    jnz     .L_vector_loop

# Scalar remainder loop (processes 1 double per iteration)
.L_scalar_loop:
    testq   %rdi, %rdi
    jz      .L_hadd               # Skip if no remainder

.L_scalar_loop_body:
    movsd   (%rsi), %xmm2         # Load x[i]
    mulsd   (%rdx), %xmm2         # Multiply by y[i]
    addsd   %xmm2, %xmm0          # Accumulate into xmm0
    addq    $8, %rsi              # Advance x pointer
    addq    $8, %rdx              # Advance y pointer
    decq    %rdi
    jnz     .L_scalar_loop_body

# Horizontal sum of vector accumulator (ymm1) and add to scalar accumulator (xmm0)
.L_hadd:
    # ymm1 = [a0, a1, a2, a3] (low 128: a0,a1 | high 128: a2,a3)
    vextractf128 $1, %ymm1, %xmm2     # xmm2 = [a2, a3]
    vaddpd       %xmm2, %xmm1, %xmm1  # xmm1 = [a0+a2, a1+a3]
    vhaddpd      %xmm1, %xmm1, %xmm1  # xmm1 = [a0+a1+a2+a3, a0+a1+a2+a3]
    vaddsd       %xmm1, %xmm0, %xmm0  # Add vector sum to scalar sum

    ret

.size dot, .-dot
