.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # We'll compute the sum of squares using AVX2 if possible
    # and fall back to scalar code for small n or remainders
    
    # Return value in xmm0 (double in lower 64 bits)
    
    test rdi, rdi           # Check if n <= 0
    jle .scalar_only
    
    # Use AVX2 to process 4 doubles at a time
    xorpd xmm0, xmm0       # sum = 0.0 (using xmm0)
    
    cmp rdi, 4
    jl .scalar_only
    
    # Process 4 elements at a time with AVX2
    vxorpd ymm1, ymm1, ymm1    # ymm1 = sum (4 doubles)
    
    mov rax, rdi            # rax = n
    shr rax, 2              # rax = n / 4
    
.avx2_loop:
    vmovupd ymm2, [rsi]     # Load 4 doubles from x
    vmulpd ymm2, ymm2, ymm2 # Multiply by themselves
    vaddpd ymm1, ymm1, ymm2 # Add to sum
    
    add rsi, 32             # Move to next 4 doubles
    dec rax
    jnz .avx2_loop
    
    # Reduce the 4 doubles in ymm1 to a single value
    vextractf128 xmm2, ymm1, 1  # Extract upper 128 bits
    vaddpd xmm1, xmm1, xmm2     # Add upper to lower
    
    vpermilpd xmm2, xmm1, 1     # Swap the two doubles in xmm1
    vaddsd xmm1, xmm1, xmm2     # Add them together
    
    # Handle remaining elements (0-3)
    mov rax, rdi
    and rax, 3              # rax = n % 4
    
    test rax, rax
    jz .take_sqrt
    
    # Process remaining 1-3 elements
.scalar_loop:
    movsd xmm2, [rsi]       # Load a double
    mulsd xmm2, xmm2        # Square it
    addsd xmm1, xmm2        # Add to sum
    
    add rsi, 8
    dec rax
    jnz .scalar_loop
    
    jmp .take_sqrt
    
.scalar_only:
    # Process all elements one at a time
    xorpd xmm1, xmm1        # sum = 0.0
    
.scalar_only_loop:
    movsd xmm2, [rsi]       # Load a double
    mulsd xmm2, xmm2        # Square it
    addsd xmm1, xmm1        # Add to sum
    
    add rsi, 8
    dec rdi
    jnz .scalar_only_loop
    
.take_sqrt:
    # Compute square root
    # xmm1 contains the sum of squares
    sqrtsd xmm0, xmm1       # xmm0 = sqrt(sum)
    
    ret
