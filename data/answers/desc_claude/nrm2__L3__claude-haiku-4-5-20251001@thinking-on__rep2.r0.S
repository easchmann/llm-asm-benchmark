.text
.globl nrm2

nrm2:
    # Compute the Euclidean norm of a vector: sqrt(sum of squares)
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = x (pointer to array of doubles)
    # Return:
    #   xmm0 = double (the norm)
    
    # Initialize sum of squares accumulator for 4 doubles at a time
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Initialize sum of squares accumulator for remaining elements
    xorpd %xmm1, %xmm1
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    # Skip loop if no complete chunks
    test %rax, %rax
    jz .L_remainder
    
    # Process 4 elements at a time (4 doubles = 32 bytes)
.L_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm2
    # Square each element
    vmulpd %ymm2, %ymm2, %ymm2
    # Add to accumulator
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Move to next 4 doubles
    add $32, %rsi
    # Decrement loop counter
    dec %rax
    jnz .L_loop
    
    # Handle remaining elements (0-3)
.L_remainder:
    # Calculate number of remaining elements
    mov %rdi, %rax
    and $3, %rax
    # Skip if no remaining elements
    test %rax, %rax
    jz .L_finalize
    
    # Process remaining elements one by one
    xor %rcx, %rcx
.L_rem_loop:
    cmp %rax, %rcx
    jge .L_finalize
    
    # Load one double from x[counter]
    movsd (%rsi,%rcx,8), %xmm2
    # Square it
    mulsd %xmm2, %xmm2
    # Add to remainder accumulator
    addsd %xmm2, %xmm1
    
    # Next element
    inc %rcx
    jmp .L_rem_loop
    
    # Finalize: combine ymm0 and xmm1, then take square root
.L_finalize:
    # Extract high 128 bits [d2, d3] from ymm0
    vextractf128 $1, %ymm0, %xmm2
    # Add to low 128 bits [d0, d1]
    vaddpd %xmm2, %xmm0, %xmm0
    
    # Now xmm0 = [d0+d2, d1+d3]
    # Swap and add to sum both elements
    vpermilpd $1, %xmm0, %xmm2
    addsd %xmm2, %xmm0
    
    # Add the remainder accumulator
    addsd %xmm1, %xmm0
    
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0
    
    ret
