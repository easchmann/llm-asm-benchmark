.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return: xmm0 = double

    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (number of 4-element chunks)
    testq   %rcx, %rcx
    jz      .Lremainder           # If n < 4, skip vector loop

    vxorpd  %ymm0, %ymm0, %ymm0   # Zero accumulator (ymm0)

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles from x
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1   # Multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # Accumulate
    addq    $32, %rsi             # Advance x pointer (4 * 8)
    addq    $32, %rdx             # Advance y pointer
    decq    %rcx
    jnz     .Lvector_loop

    # Horizontal sum of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1 # Extract high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0   # Horizontal add: xmm0[0] = sum of 4 elements

.Lremainder:
    andq    $3, %rdi              # rdi = n % 4
    testq   %rdi, %rdi
    jz      .Ldone                # No remainder

    movq    %rdi, %rcx            # rcx = remainder count (1..3)

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         # Load x[i]
    vmulsd  (%rdx), %xmm1, %xmm1  # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0   # Accumulate into xmm0[0]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size dot, .-dot
