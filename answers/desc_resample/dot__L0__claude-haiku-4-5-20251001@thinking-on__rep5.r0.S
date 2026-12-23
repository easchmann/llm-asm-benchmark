.globl dot
dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x pointer (double array)
    # rdx = y pointer (double array)
    
    # Initialize accumulator to 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Element counter
    xor %rax, %rax
    
    # Check if we have at least 4 elements
    cmp $4, %rdi
    jl scalar_end
    
    # Calculate the last index where we can start a 4-element load
    lea -3(%rdi), %rcx      # rcx = n - 3
    
avx_loop:
    cmp %rax, %rcx
    jl scalar_end
    
    # Load 4 doubles from both x and y arrays
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    
    # Multiply x[i:i+3] * y[i:i+3]
    vmulpd %ymm1, %ymm2, %ymm1
    
    # Accumulate to ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Process next 4 elements
    add $4, %rax
    jmp avx_loop

scalar_end:
    # Handle remaining elements (0-3)
scalar_loop:
    cmp %rax, %rdi
    jle sum_result
    
    # Load and multiply single elements
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add to low 64-bits of xmm0
    addsd %xmm1, %xmm0
    
    # Next element
    inc %rax
    jmp scalar_loop

sum_result:
    # Reduce ymm0 (4 doubles) to scalar result in xmm0
    # Extract high 128 bits [d2, d3] from ymm0
    vextractf128 $1, %ymm0, %xmm1
    
    # Add high and low 128-bit parts: [d0+d2, d1+d3]
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal add to sum adjacent pairs
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Result in xmm0 (System V calling convention for double return)
    ret
