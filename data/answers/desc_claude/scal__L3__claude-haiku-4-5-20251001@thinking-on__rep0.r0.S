.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double to multiply by)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle .L_end
    
    # Broadcast scalar a to all 4 positions in a 256-bit register
    vbroadcastsd %xmm0, %ymm1
    
    xor %rax, %rax  # loop counter / index
    
.L_vector_loop:
    # Calculate remaining elements
    mov %rdi, %rcx
    sub %rax, %rcx
    
    # Process 4 elements at a time if we have at least 4 remaining
    cmp $4, %rcx
    jl .L_scalar_loop
    
    # Load 4 doubles
    vmovupd (%rsi, %rax, 8), %ymm2
    # Multiply each by a (broadcasted in ymm1)
    vmulpd %ymm1, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    add $4, %rax
    jmp .L_vector_loop
    
.L_scalar_loop:
    # Handle remaining 1-3 elements
    cmp %rax, %rdi
    jle .L_end
    
    # Load one double
    movsd (%rsi, %rax, 8), %xmm2
    # Multiply by a
    mulsd %xmm0, %xmm2
    # Store back
    movsd %xmm2, (%rsi, %rax, 8)
    
    add $1, %rax
    jmp .L_scalar_loop
    
.L_end:
    ret
