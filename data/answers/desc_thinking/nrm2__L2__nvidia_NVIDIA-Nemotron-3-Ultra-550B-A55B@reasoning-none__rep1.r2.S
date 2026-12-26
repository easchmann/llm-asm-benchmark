.section .text
.global nrm2
.type nrm2, @function

nrm2:
    # Arguments: n (count) in %rdi, x (pointer) in %rsi
    # Return: double in %xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    # Clear YMM accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Check if we have at least 4 elements for vector loop
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles (256 bits)
    vmovupd (%rsi), %ymm1
    # Square
    vmulpd  %ymm1, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointer by 32 bytes (4 doubles)
    addq    $32, %rsi
    # Decrement count by 4
    subq    $4, %rdi
    # Continue if count >= 4
    cmpq    $4, %rdi
    jge     .Lvector_loop

    # Horizontal sum of ymm0 -> xmm0
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Horizontal add within xmm0: [a+b, c+d] -> [a+b+c+d, ...]
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] holds the sum of the vector portion

.Lscalar_loop:
    # Process remaining 0-3 elements
    testq   %rdi, %rdi
    jz      .Lsqrt

    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
