.text
.globl scal
.type scal, @function
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double precision)
    # rsi = x (pointer to array of doubles)
    
    # Early exit if n <= 0
    test %rdi, %rdi
    jle .L_done
    
    # Broadcast the scalar 'a' to all 4 positions in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # r8 = pointer to current element
    mov %rsi, %r8
    
    # rcx = number of remaining elements
    mov %rdi, %rcx
    
    # Process 4 elements at a time
    cmp $4, %rcx
    jl .L_scalar_loop
    
.L_vector_loop:
    # Load 4 doubles (32 bytes)
    vmovupd (%r8), %ymm1
    
    # Multiply by scalar (broadcast in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store result back
    vmovupd %ymm1, (%r8)
    
    # Move to next 4 elements (32 bytes)
    add $32, %r8
    sub $4, %rcx
    
    # Check if we have at least 4 more elements
    cmp $4, %rcx
    jge .L_vector_loop
    
.L_scalar_loop:
    # Handle remaining elements (0-3)
    test %rcx, %rcx
    jle .L_done
    
    # Load one double
    movsd (%r8), %xmm1
    
    # Multiply by scalar (xmm0 still contains 'a')
    mulsd %xmm0, %xmm1
    
    # Store result back
    movsd %xmm1, (%r8)
    
    # Move to next element (8 bytes)
    add $8, %r8
    dec %rcx
    
    # Continue to next element
    jmp .L_scalar_loop
    
.L_done:
    ret
.size scal, .-scal
