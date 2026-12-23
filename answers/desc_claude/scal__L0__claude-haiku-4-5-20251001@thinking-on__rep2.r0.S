.globl scal
scal:
    # Arguments:
    # rdi = n (long) - number of elements
    # xmm0 = a (double) - scalar multiplier
    # rsi = x (double *) - pointer to array
    
    test %rdi, %rdi
    jle .done
    
    # Broadcast scalar a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    xor %rax, %rax      # i = 0
    
.vector_loop:
    # Check if we have at least 4 elements remaining
    mov %rdi, %rcx
    sub %rax, %rcx      # rcx = n - i
    cmp $4, %rcx
    jl .scalar_loop
    
    # Load 4 doubles from x[i:i+4]
    vmovupd (%rsi, %rax, 8), %ymm2
    
    # Multiply: ymm2 = ymm2 * ymm1 (each element multiplied by a)
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store back to x[i:i+4]
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    # i += 4
    add $4, %rax
    jmp .vector_loop
    
.scalar_loop:
    # Process remaining elements one by one
    cmp %rdi, %rax
    jge .done
    
    # Load one double from x[i]
    movsd (%rsi, %rax, 8), %xmm2
    
    # Multiply: xmm2 = xmm2 * xmm0 (element multiplied by a)
    mulsd %xmm0, %xmm2
    
    # Store back to x[i]
    movsd %xmm2, (%rsi, %rax, 8)
    
    # i += 1
    inc %rax
    jmp .scalar_loop
    
.done:
    ret
