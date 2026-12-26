.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double precision)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jz .done
    
    # Duplicate the scalar a to [a, a] in xmm0 using unpcklpd
    # unpcklpd copies low 64 bits to high 64 bits
    unpcklpd %xmm0, %xmm0
    
    # Broadcast [a, a] to [a, a, a, a] in ymm2
    # vinsertf128 inserts xmm0 into upper 128 bits of ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm2
    
    # Initialize loop counter (element index)
    xor %rcx, %rcx
    
.loop_avx2:
    # Check if we have at least 4 elements remaining
    cmp $4, %rdi
    jl .loop_scalar
    
    # Load 4 doubles (32 bytes)
    vmovupd (%rsi, %rcx, 8), %ymm3
    
    # Multiply by [a, a, a, a]
    vmulpd %ymm2, %ymm3, %ymm3
    
    # Store 4 doubles back
    vmovupd %ymm3, (%rsi, %rcx, 8)
    
    # Next iteration: 4 elements
    add $4, %rcx
    sub $4, %rdi
    jmp .loop_avx2
    
.loop_scalar:
    # Check if any elements remaining
    test %rdi, %rdi
    jz .done
    
    # Load 1 double
    movsd (%rsi, %rcx, 8), %xmm3
    
    # Multiply by a (lower 64 bits of xmm0)
    mulsd %xmm0, %xmm3
    
    # Store 1 double
    movsd %xmm3, (%rsi, %rcx, 8)
    
    # Next iteration: 1 element
    inc %rcx
    dec %rdi
    jmp .loop_scalar
    
.done:
    ret
