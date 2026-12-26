.globl scal

scal:
    # rdi = n (number of doubles)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle .done
    
    cmp $4, %rdi
    jl .scalar_loop
    
    # Broadcast scalar to all 4 positions in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of full 4-double chunks
    mov %rdi, %rax
    shr $2, %rax
    
.vector_loop:
    # Load 4 doubles from memory
    vmovupd (%rsi), %ymm1
    
    # Multiply by scalar
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back to memory
    vmovupd %ymm1, (%rsi)
    
    # Move to next 4 doubles (4 * 8 = 32 bytes)
    add $32, %rsi
    
    dec %rax
    jnz .vector_loop
    
    # Calculate remaining elements: n % 4
    and $3, %rdi
    
    test %rdi, %rdi
    jz .done
    
.scalar_loop:
    # Load one double
    movsd (%rsi), %xmm1
    
    # Multiply by scalar
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi)
    
    # Move to next double
    add $8, %rsi
    
    dec %rdi
    jnz .scalar_loop
    
.done:
    ret
