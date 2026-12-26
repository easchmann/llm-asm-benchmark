.globl nrm2
nrm2:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    #
    # Returns:
    # xmm0 = result (double)
    
    # Initialize vector accumulator (accumulates 4 doubles at a time)
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Initialize scalar accumulator (accumulates remaining elements)
    xorpd %xmm2, %xmm2
    
    # Check if n <= 0 (though problem states n >= 1)
    test %rdi, %rdi
    jle .finish
    
    # Calculate number of 4-element blocks: n / 4
    mov %rdi, %rax
    shr $2, %rax
    
    # Initialize element index counter
    xor %rcx, %rcx
    
    # If no 4-element blocks, jump to remainder handling
    test %rax, %rax
    jz .remainder
    
    # Main loop: process 4 elements at a time using AVX2
.vector_loop:
    # Load 4 doubles from x[rcx..rcx+3]
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Compute x[i]^2 for all 4 elements
    vmulpd %ymm1, %ymm1, %ymm1
    
    # Add to vector accumulator
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Move to next 4 elements
    add $4, %rcx
    
    # Loop while rcx < n/4
    cmp %rax, %rcx
    jl .vector_loop
    
    # Handle remaining 1-3 elements
.remainder:
    # Calculate remainder: n % 4
    mov %rdi, %rax
    and $3, %rax
    
    # If no remainder, skip to finish
    test %rax, %rax
    jz .finish
    
    # Scalar loop: process remaining elements
.scalar_loop:
    # Load one double from x[rcx]
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Square it
    mulsd %xmm1, %xmm1
    
    # Add to scalar accumulator
    addsd %xmm1, %xmm2
    
    # Move to next element
    add $1, %rcx
    
    # Loop while rcx < n
    cmp %rdi, %rcx
    jl .scalar_loop
    
    # Finish: combine accumulators and compute square root
.finish:
    # Add scalar accumulator to low 64 bits of vector accumulator
    addsd %xmm2, %xmm0
    
    # Horizontal sum: extract upper 128 bits and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Now xmm0 contains 2 doubles: [a, b]
    # Perform horizontal sum by swapping and adding
    pshufd $0x4e, %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    # xmm0[63:0] now contains the sum of all squares
    # Take the square root
    sqrtsd %xmm0, %xmm0
    
    ret
