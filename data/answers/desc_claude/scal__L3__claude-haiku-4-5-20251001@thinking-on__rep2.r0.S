.text
.globl scal

scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar a to ymm0 for SIMD operations
    vbroadcastsd %xmm0, %ymm0
    
    # rax will be our loop index
    xor %rax, %rax
    
    # Process 4 elements at a time
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4
    
    test %rcx, %rcx
    jz .L_remainder
    
.L_loop_4:
    # Load 4 doubles, multiply by scalar, store back
    vmulpd (%rsi, %rax, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    add $4, %rax
    dec %rcx
    jnz .L_loop_4
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx
    
    test %rcx, %rcx
    jz .L_done
    
.L_loop_1:
    # Load single double, multiply by scalar, store back
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    
    add $1, %rax
    dec %rcx
    jnz .L_loop_1
    
.L_done:
    vzeroupper
    ret
