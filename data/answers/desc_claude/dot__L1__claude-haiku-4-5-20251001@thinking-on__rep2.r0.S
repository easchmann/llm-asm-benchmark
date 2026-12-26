.globl dot
dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # Return value in xmm0
    
    xorpd %xmm0, %xmm0         # Initialize sum to 0.0
    test %rdi, %rdi            # Check if n > 0
    jz .done
    
    cmp $4, %rdi               # Check if n >= 4
    jl .scalar_only
    
    # AVX2 vectorized loop for n >= 4
    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0.0
    
.avx2_loop:
    vmovupd 0(%rsi), %ymm1      # Load 4 elements from x
    vmovupd 0(%rdx), %ymm2      # Load 4 elements from y
    vmulpd %ymm1, %ymm2, %ymm1  # Multiply element-wise
    vaddpd %ymm1, %ymm0, %ymm0  # Accumulate sum
    
    add $32, %rsi               # Move 4 * 8 bytes
    add $32, %rdx
    
    dec %rcx
    jnz .avx2_loop
    
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [c, d]
    vaddpd %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
    vhaddpd %xmm1, %xmm1, %xmm0    # xmm0 = [sum, ...]
    
    # Process remaining elements (n % 4)
    mov %rdi, %rcx
    and $3, %rcx
    jz .done
    
.scalar_remainder:
    movsd 0(%rsi), %xmm1
    movsd 0(%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .scalar_remainder
    jmp .done
    
.scalar_only:
    # For n < 4, process all elements
    mov %rdi, %rcx
    
.scalar_loop:
    movsd 0(%rsi), %xmm1
    movsd 0(%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .scalar_loop
    
.done:
    vzeroupper                  # Clear upper 128 bits of ymm registers
    ret
