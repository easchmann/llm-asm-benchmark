    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V calling convention:
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    # Return value in %xmm0

    # We'll use a simple scalar loop for clarity and correctness.
    # n is at least 1, so we don't need to handle n=0 specially.
    
    # Move n to a counter register
    mov %rdi, %rcx        # rcx = n (loop counter)
    # %rsi already points to x[0]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0    # xmm0 = 0.0
    
    .Lloop:
    # Check if counter is zero
    test %rcx, %rcx
    je .Lend_loop
        
    # Load x[i] into xmm1
    movsd (%rsi), %xmm1
    
    # Compute x[i] * x[i]
    # Use mulsd for scalar double multiplication
    mulsd %xmm1, %xmm1    # xmm1 = xmm1 * xmm1
    
    # Add to accumulated sum
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    # Increment pointer
    addq $8, %rsi         # rsi += 8 (next double)
    
    # Decrement counter
    decq %rcx
    
    jmp .Lloop

.Lend_loop:
    # Compute sqrt of the sum
    sqrtsd %xmm0, %xmm0
    
    # Return in %xmm0
    ret
    .size nrm2, .-nrm2
