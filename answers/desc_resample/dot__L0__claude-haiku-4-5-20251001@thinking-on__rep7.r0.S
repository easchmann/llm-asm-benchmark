.text
.globl dot

dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to first array)
    # rdx = y (pointer to second array)
    # Return value in xmm0 (double)
    
    # Initialize accumulator to 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of 4-element (256-bit) iterations
    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    test %rcx, %rcx
    jz .remainder_only
    
.vector_loop:
    # Load x[i:i+4] and y[i:i+4]
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    
    # Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Move to next 4 elements (32 bytes)
    add $32, %rsi
    add $32, %rdx
    
    dec %rcx
    jnz .vector_loop
    
.remainder_only:
    # Handle remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx
    jz .sum_vector
    
.scalar_loop:
    # Load x[i] and y[i]
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .scalar_loop
    
.sum_vector:
    # Sum the 4 accumulated doubles in ymm0 into xmm0
    # Extract upper 128 bits and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontally add the two doubles in xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Clear upper 128 bits of YMM registers for performance
    vzeroupper
    
    ret
