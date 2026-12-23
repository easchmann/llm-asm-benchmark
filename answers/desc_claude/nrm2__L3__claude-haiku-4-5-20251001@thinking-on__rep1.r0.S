.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # Return value in xmm0 (double)
    
    # Check if n < 1
    cmp $1, %rdi
    jl .return_zero
    
    # Save n for later use
    mov %rdi, %r10
    
    # Initialize sum to 0
    xorpd %xmm0, %xmm0
    
    # Check if we have at least 4 elements for vectorization
    cmp $4, %rdi
    jl .scalar_only
    
    # Initialize 256-bit accumulator
    vpxor %ymm1, %ymm1, %ymm1
    
    # Calculate number of 4-element groups
    shr $2, %rdi          # rdi = n / 4
    
    xor %rcx, %rcx        # rcx = current index
    
.vector_loop:
    # Check if we're done with 4-element groups
    test %rdi, %rdi
    jz .vector_to_scalar
    
    # Load 4 doubles from memory
    vmovupd (%rsi, %rcx, 8), %ymm2
    
    # Square each element
    vmulpd %ymm2, %ymm2, %ymm2
    
    # Add to accumulator
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Move to next 4 elements
    add $4, %rcx
    dec %rdi
    jmp .vector_loop
    
.vector_to_scalar:
    # Convert ymm1 (which contains 4 doubles) to scalar sum
    vextractf128 $1, %ymm1, %xmm2
    movapd %xmm1, %xmm3
    addpd %xmm2, %xmm3
    
    # Horizontal add: xmm3 = [a+c, b+d]
    movapd %xmm3, %xmm2
    shufpd $1, %xmm3, %xmm2
    addpd %xmm2, %xmm3
    
    movsd %xmm3, %xmm0
    
    # Process remaining elements (n % 4)
    mov %r10, %rax
    and $3, %rax
    
.scalar_remainder:
    test %rax, %rax
    jz .compute_sqrt
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    dec %rax
    jmp .scalar_remainder
    
.scalar_only:
    xor %rcx, %rcx
    
.scalar_loop:
    cmp %rcx, %r10
    jle .compute_sqrt
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .scalar_loop
    
.compute_sqrt:
    sqrtsd %xmm0, %xmm0
    ret
    
.return_zero:
    xorpd %xmm0, %xmm0
    ret
