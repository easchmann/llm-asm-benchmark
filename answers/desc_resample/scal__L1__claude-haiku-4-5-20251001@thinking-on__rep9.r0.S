.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    # Save scalar for later use
    movapd %xmm0, %xmm7
    
    # Broadcast scalar to all 4 lanes of ymm0
    vbroadcastsd %xmm7, %ymm0
    
    # Process 4 elements at a time
    mov %rdi, %rax        # rax = n
    shr $2, %rax          # rax = n / 4 (number of 4-element chunks)
    
    cmp $0, %rax
    je .Lremainder
    
.Lvector_loop:
    # Load 4 doubles, multiply by scalar, store back
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    
    add $32, %rsi         # 4 * 8 bytes = 32 bytes
    dec %rax
    jnz .Lvector_loop
    
.Lremainder:
    # Handle remaining elements (0-3)
    and $3, %rdi          # rdi = n % 4
    
    cmp $0, %rdi
    je .Ldone
    
.Lscalar_loop:
    # Load, multiply, store one double at a time
    movsd (%rsi), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rsi)
    
    add $8, %rsi
    dec %rdi
    jnz .Lscalar_loop
    
.Ldone:
    ret
