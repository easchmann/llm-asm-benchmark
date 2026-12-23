.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # Return value in xmm0 (double in lower 64 bits)
    
    testq rdi, rdi           # Check if n <= 0
    jle .scalar_only
    
    # Use AVX2 to process 4 doubles at a time
    vxorpd %ymm1, %ymm1, %ymm1    # ymm1 = sum (4 doubles)
    
    cmpq $4, rdi
    jl .scalar_only
    
    # Process 4 elements at a time with AVX2
    movq rdi, %rax            # rax = n
    shrq $2, %rax              # rax = n / 4
    
.avx2_loop:
    vmovupd (%rsi), %ymm2     # Load 4 doubles from x
    vmulpd %ymm2, %ymm2, %ymm2 # Multiply by themselves
    vaddpd %ymm2, %ymm1, %ymm1 # Add to sum
    
    addq $32, %rsi             # Move to next 4 doubles
    decq %rax
    jnz .avx2_loop
    
    # Reduce the 4 doubles in ymm1 to a single value
    vextractf128 $1, %ymm1, %xmm2  # Extract upper 128 bits
    vaddpd %xmm2, %xmm1, %xmm1     # Add upper to lower
    
    vpermilpd $1, %xmm1, %xmm2     # Swap the two doubles in xmm1
    vaddsd %xmm2, %xmm1, %xmm1     # Add them together
    
    # Handle remaining elements (0-3)
    movq rdi, %rax
    andq $3, %rax              # rax = n % 4
    
    testq %rax, %rax
    jz .take_sqrt
    
    # Process remaining 1-3 elements
.scalar_loop:
    movsd (%rsi), %xmm2        # Load a double
    mulsd %xmm2, %xmm2         # Square it
    addsd %xmm2, %xmm1         # Add to sum
    
    addq $8, %rsi
    decq %rax
    jnz .scalar_loop
    
    jmp .take_sqrt
    
.scalar_only:
    # Process all elements one at a time
    vxorpd %xmm1, %xmm1, %xmm1        # sum = 0.0
    
.scalar_only_loop:
    movsd (%rsi), %xmm2        # Load a double
    mulsd %xmm2, %xmm2         # Square it
    addsd %xmm2, %xmm1         # Add to sum
    
    addq $8, %rsi
    decq rdi
    jnz .scalar_only_loop
    
.take_sqrt:
    # Compute square root
    # xmm1 contains the sum of squares
    sqrtsd %xmm1, %xmm0        # xmm0 = sqrt(sum)
    
    ret
