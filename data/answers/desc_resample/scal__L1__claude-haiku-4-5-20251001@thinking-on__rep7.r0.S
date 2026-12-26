.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast scalar 'a' to all 4 elements of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of full 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    test %rax, %rax
    jz .remainder
    
.vector_loop:
    # Load 4 doubles, multiply by broadcasted 'a', store back
    vmulpd (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    add $32, %rsi
    dec %rax
    jnz .vector_loop
    
.remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done
    
.scalar_loop:
    # Process remaining elements one at a time
    vmulsd (%rsi), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rax
    jnz .scalar_loop
    
.done:
    # Clear upper 128 bits of ymm registers for ABI compliance
    vzeroupper
    ret
