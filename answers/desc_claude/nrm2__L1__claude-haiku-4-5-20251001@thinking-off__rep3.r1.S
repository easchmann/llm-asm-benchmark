.globl nrm2

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # Initialize sum accumulators to 0
    vxorpd %xmm0, %xmm0, %xmm0    # xmm0 = 0.0 (main accumulator, lower 128 bits)
    vxorpd %ymm1, %ymm1, %ymm1    # ymm1 = 0.0 (AVX2 accumulator for vectorized loop)
    
    # Check if we have at least 4 elements for AVX2 processing
    cmp $4, %rdi
    jl .scalar_only
    
    # Calculate number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax                   # rax = n / 4
    
.avx2_loop:
    # Load 4 doubles (32 bytes) from x
    vmovupd (%rsi), %ymm2          # ymm2 = [x[0], x[1], x[2], x[3]]
    
    # Square each element
    vmulpd %ymm2, %ymm2, %ymm2     # ymm2 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2]
    
    # Add to accumulator
    vaddpd %ymm2, %ymm1, %ymm1     # ymm1 += ymm2
    
    # Move to next 4 elements
    add $32, %rsi                  # rsi += 32 bytes (4 doubles)
    dec %rax
    jnz .avx2_loop
    
    # Extract and sum the 256-bit result into xmm0
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = high 128 bits of ymm1
    vaddpd %xmm2, %xmm1, %xmm1     # xmm1 (low 128 bits) += xmm2 (high 128 bits)
    
    # Horizontal add within xmm1 to get scalar result
    movapd %xmm1, %xmm2
    shufpd $1, %xmm2, %xmm2        # xmm2 = [x[1], x[0]]
    addsd %xmm2, %xmm1             # xmm1[0] = xmm1[0] + xmm1[1]
    
    # Move result to xmm0
    movsd %xmm1, %xmm0
    
    # Handle remaining elements (n % 4)
    mov %rdi, %rax
    and $3, %rax                   # rax = n % 4
    test %rax, %rax
    jz .compute_sqrt
    
.scalar_loop:
    # Process remaining elements one by one
    movsd (%rsi), %xmm1            # xmm1 = x[i]
    mulsd %xmm1, %xmm1             # xmm1 = x[i]^2
    addsd %xmm1, %xmm0             # xmm0 += x[i]^2
    
    add $8, %rsi
    dec %rax
    jnz .scalar_loop
    
    jmp .compute_sqrt
    
.scalar_only:
    # Process all elements one by one if n < 4
    mov %rdi, %rax
    
.scalar_only_loop:
    movsd (%rsi), %xmm1            # xmm1 = x[i]
    mulsd %xmm1, %xmm1             # xmm1 = x[i]^2
    addsd %xmm1, %xmm0             # xmm0 += x[i]^2
    
    add $8, %rsi
    dec %rax
    jnz .scalar_only_loop
    
.compute_sqrt:
    # Compute square root of the sum
    sqrtsd %xmm0, %xmm0
    
    ret
