.globl scal
scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier)
    # rsi = x (pointer to array of doubles)
    
    # Early exit if n <= 0
    test %rdi, %rdi
    jle .Lreturn
    
    # Broadcast a to all 4 elements of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize loop counter to 0
    xor %rax, %rax
    
.Lloop:
    # Calculate remaining elements: rcx = n - rax
    mov %rdi, %rcx
    sub %rax, %rcx
    
    # If less than 4 elements remain, process individually
    cmp $4, %rcx
    jl .Lremainder
    
    # Load 4 consecutive doubles starting at x[rax]
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Multiply each by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back to x[rax] through x[rax+3]
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    jmp .Lloop

.Lremainder:
    # Process remaining 1-3 elements
    test %rcx, %rcx
    jle .Lreturn
    
    # Load one double from x[rax]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Store back to x[rax]
    movsd %xmm1, (%rsi, %rax, 8)
    
    # Move to next element
    inc %rax
    
    # Repeat if more elements
    cmp %rax, %rdi
    jg .Lremainder

.Lreturn:
    ret
