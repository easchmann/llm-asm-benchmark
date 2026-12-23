.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array)
    
    # Broadcast scalar a to 4 doubles in a 256-bit register
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize index counter
    xor %rax, %rax
    
    # Calculate number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx
    
    # Main loop: process 4 doubles at a time
    test %rcx, %rcx
    jz .process_remainder
    
.loop4:
    # Load 4 doubles from x[index]
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Multiply by scalar
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back to x[index]
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    dec %rcx
    jnz .loop4
    
.process_remainder:
    # Handle remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .done
    
.loop1:
    # Load one double
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by scalar
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi, %rax, 8)
    
    # Move to next element
    inc %rax
    dec %rcx
    jnz .loop1
    
.done:
    ret
