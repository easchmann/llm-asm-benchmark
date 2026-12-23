.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # Return value in xmm0 (double)
    
    # Initialize sum to 0
    vpxor %ymm0, %ymm0, %ymm0      # ymm0 = 0.0 (sum accumulator)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .sum_complete
    
    # Calculate number of 4-element blocks
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    test %rax, %rax
    jz .scalar_start
    
.avx2_loop:
    # Load 4 doubles
    vmovupd (%rsi), %ymm1   # ymm1 = [x[i], x[i+1], x[i+2], x[i+3]]
    
    # Multiply by itself and add to sum
    vmulpd %ymm1, %ymm1, %ymm1  # ymm1 = [x[i]^2, x[i+1]^2, x[i+2]^2, x[i+3]^2]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 += ymm1
    
    # Move to next 4 elements
    add $32, %rsi           # Move pointer by 4 * 8 bytes
    dec %rax
    jnz .avx2_loop
    
.scalar_start:
    # Handle remaining elements (n mod 4)
    mov %rdi, %rax
    and $3, %rax            # rax = n mod 4
    test %rax, %rax
    jz .sum_complete
    
.scalar_loop:
    movsd (%rsi), %xmm1     # xmm1 = x[i]
    mulsd %xmm1, %xmm1      # xmm1 = x[i] * x[i]
    addsd %xmm1, %xmm0      # xmm0 += xmm1
    
    add $8, %rsi            # Move to next element
    dec %rax
    jnz .scalar_loop
    
.sum_complete:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0     # Add high and low
    # Horizontal add within xmm0
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0
    
    vzeroupper              # Clear upper bits of ymm registers
    ret
