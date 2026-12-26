.text
.globl dot

dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # rdx = y (pointer to array of doubles)
    # Return value: xmm0 (dot product)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .L_zero
    
    # Initialize loop counter and accumulator
    xor %rax, %rax
    vxorpd %xmm0, %xmm0, %xmm0
    
    # Check if we can process vectors (n >= 4)
    cmp $4, %rdi
    jl .L_scalar_loop
    
    # Initialize vector accumulator and compute vector limit
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %rcx
    and $-4, %rcx               # rcx = (n / 4) * 4
    
    # Vector loop: process 4 doubles at a time
.L_vec_loop:
    vmovupd (%rsi,%rax,8), %ymm1  # Load x[i:i+3]
    vmulpd (%rdx,%rax,8), %ymm1, %ymm1  # Multiply by y[i:i+3]
    vaddpd %ymm1, %ymm0, %ymm0   # Accumulate
    
    add $4, %rax
    cmp %rax, %rcx
    jg .L_vec_loop
    
    # Horizontal reduction: sum the 4 doubles in ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0     # Add to lower 128 bits
    vpermilpd $1, %xmm0, %xmm1     # Shuffle to get second double
    vaddsd %xmm1, %xmm0, %xmm0     # Final sum of both
    
    # Scalar loop: process remaining elements
.L_scalar_loop:
    cmp %rax, %rdi
    jle .L_done
    
    movsd (%rsi,%rax,8), %xmm1  # Load x[i]
    mulsd (%rdx,%rax,8), %xmm1  # Multiply by y[i]
    addsd %xmm1, %xmm0         # Accumulate
    
    inc %rax
    jmp .L_scalar_loop
    
    # Return zero if n <= 0
.L_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    
.L_done:
    ret
