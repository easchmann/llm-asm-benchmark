.section .text
.globl scal

scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double, the multiplier)
    # rsi = x (pointer to array of doubles)
    
    # Return if n <= 0
    test %rdi, %rdi
    jle .L_done
    
    # Initialize loop index
    xor %rax, %rax
    
    # Broadcast 'a' into all 4 positions of ymm1 for AVX2 vectorization
    vbroadcastsd %xmm0, %ymm1
    
.L_loop_vec:
    # Check if there are at least 4 elements remaining
    mov %rax, %rcx
    add $4, %rcx
    cmp %rdi, %rcx
    jg .L_loop_scalar
    
    # Load 4 doubles from x[i:i+4]
    vmovupd (%rsi, %rax, 8), %ymm2
    
    # Multiply each by 'a'
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store results back
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    jmp .L_loop_vec
    
.L_loop_scalar:
    # Handle remaining elements (0-3) one by one
    cmp %rax, %rdi
    jle .L_done
    
    # Load x[i]
    movsd (%rsi, %rax, 8), %xmm2
    
    # Multiply by 'a'
    mulsd %xmm0, %xmm2
    
    # Store back to x[i]
    movsd %xmm2, (%rsi, %rax, 8)
    
    # Next element
    inc %rax
    jmp .L_loop_scalar
    
.L_done:
    ret
