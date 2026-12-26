.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar to all doubles in ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Initialize index register
    xor %rax, %rax
    
    # Calculate number of 4-element chunks (n / 4)
    mov %rdi, %rcx
    shr $2, %rcx
    
    # Process 4 elements at a time if any full chunks exist
    test %rcx, %rcx
    jz .remainder
    
.loop4:
    # Load 4 doubles: x[i], x[i+1], x[i+2], x[i+3]
    vmovupd (%rsi, %rax, 8), %ymm2
    
    # Multiply by scalar: ymm2 *= a
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store result back
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    
    # Decrement chunk counter
    dec %rcx
    jnz .loop4
    
.remainder:
    # Calculate remaining elements: n % 4
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .done
    
.loop1:
    # Load one double: x[i]
    movsd (%rsi, %rax, 8), %xmm2
    
    # Multiply by scalar: xmm2 *= a
    mulsd %xmm0, %xmm2
    
    # Store result back
    movsd %xmm2, (%rsi, %rax, 8)
    
    # Move to next element
    inc %rax
    
    # Decrement element counter
    dec %rcx
    jnz .loop1
    
.done:
    ret
