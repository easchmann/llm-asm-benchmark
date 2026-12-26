.globl nrm2

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # xmm0 = result (return value)
    
    # Initialize sum to 0
    vxorpd %xmm0, %xmm0, %xmm0    # xmm0 = 0.0 (sum accumulator)
    vxorpd %xmm1, %xmm1, %xmm1    # xmm1 = 0.0 (for AVX2, second sum)
    
    # Handle the loop with AVX2 (processing 4 doubles at a time)
    cmp $4, %rdi
    jl .scalar_loop
    
    # Calculate number of 4-double chunks
    mov %rdi, %rax
    shr $2, %rax                   # rax = n / 4
    
.avx2_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm2          # ymm2 = [x[0], x[1], x[2], x[3]]
    
    # Multiply by itself
    vmulpd %ymm2, %ymm2, %ymm2     # ymm2 = [x[0]^2, x[1]^2, x[2]^2, x[3]^2]
    
    # Add to accumulator
    vaddpd %ymm2, %ymm0, %ymm0     # xmm0 += ymm2
    
    # Move to next 4 elements
    add $32, %rsi                  # rsi += 4 * 8 bytes
    dec %rax
    jnz .avx2_loop
    
    # Extract sum from ymm0 (horizontal add)
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = high 128 bits of ymm0
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = low + high
    
    # Horizontal add within xmm0
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    # Handle remaining elements
    mov %rdi, %rax
    and $3, %rax                   # rax = n % 4
    test %rax, %rax
    jz .compute_sqrt
    
.scalar_loop:
    # Process remaining elements one by one
    movsd (%rsi), %xmm1            # xmm1 = x[i]
    mulsd %xmm1, %xmm1             # xmm1 = x[i] * x[i]
    addsd %xmm1, %xmm0             # xmm0 += x[i]^2
    
    add $8, %rsi
    dec %rax
    jnz .scalar_loop
    
.compute_sqrt:
    # Compute square root of the sum
    sqrtsd %xmm0, %xmm0
    
    ret
