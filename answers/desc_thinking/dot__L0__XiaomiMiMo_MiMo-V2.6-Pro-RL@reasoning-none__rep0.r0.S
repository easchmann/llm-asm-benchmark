    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments:
    #   rdi: n
    #   rsi: x (pointer to double)
    #   rdx: y (pointer to double)

    # Initialize accumulator `s = 0.0`
    xorpd   %xmm0, %xmm0

    # Handle n < 4 (vector size)
    cmpq    $4, %rdi
    jl      .Lscalar

    # --- AVX Vectorized Loop (Process 4 elements per iteration) ---
.Lvector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles from x
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y
    vfmadd231pd %ymm1, %ymm2, %ymm0 # FMA: ymm0 = ymm0 + (ymm1 * ymm2)
    
    addq    $32, %rsi             # Advance x pointer by 4 doubles
    addq    $32, %rdx             # Advance y pointer by 4 doubles
    
    subq    $4, %rdi              # Decrement remaining count
    cmpq    $4, %rdi              # Check if at least 4 elements remain
    jge     .Lvector_loop

    # Horizontal sum of the 4-lane accumulator ymm0
    # Extract upper 128 bits (xmm2) and lower 128 bits (xmm3)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm3   # Add [top, bottom] to get sum of pairs
    # Now xmm3 contains [sum of 0+2, sum of 1+3] -> moves to xmm0
    vmovapd %xmm3, %xmm0
    
    # --- Scalar Loop (Process remaining 0, 1, 2, or 3 elements) ---
.Lscalar:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1         # Load x[i]
    vmovsd  (%rdx), %xmm2         # Load y[i]
    vfmadd231sd %xmm1, %xmm2, %xmm0 # xmm0 = xmm0 + (xmm1 * xmm2)
    
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    # Final horizontal sum of the 128-bit accumulator (xmm0 = [a, b])
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [b, a]
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = a + b
    
    vzeroupper
    ret
