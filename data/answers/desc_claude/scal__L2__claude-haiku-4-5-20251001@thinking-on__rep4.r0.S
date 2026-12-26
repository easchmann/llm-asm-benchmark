.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, as double)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar a from xmm0 to ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # rax = number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    # rdi = number of remaining elements (1-3)
    and $3, %rdi
    
.loop_4:
    test %rax, %rax
    jz .loop_1
    
    # Load and multiply 4 doubles
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    
    # Move to next 4 elements (32 bytes)
    add $32, %rsi
    dec %rax
    jnz .loop_4
    
.loop_1:
    test %rdi, %rdi
    jz .done
    
    # Load and multiply 1 double
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    
    # Move to next element (8 bytes)
    add $8, %rsi
    dec %rdi
    jnz .loop_1
    
.done:
    retq
