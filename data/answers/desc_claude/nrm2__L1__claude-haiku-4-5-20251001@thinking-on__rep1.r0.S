.globl nrm2
nrm2:
    # rdi = n
    # rsi = x (pointer to double array)
    
    xorpd %xmm0, %xmm0  # Accumulator 0
    xorpd %xmm1, %xmm1  # Accumulator 1
    xorpd %xmm2, %xmm2  # Accumulator 2
    xorpd %xmm3, %xmm3  # Accumulator 3
    
    mov %rdi, %rcx
    shr $2, %rcx        # rcx = n / 4
    
    cmp $0, %rcx
    je .handle_remainder
    
.main_loop:
    movsd 0(%rsi), %xmm4
    movsd 8(%rsi), %xmm5
    movsd 16(%rsi), %xmm6
    movsd 24(%rsi), %xmm7
    
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    mulsd %xmm7, %xmm7
    
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm2
    addsd %xmm7, %xmm3
    
    add $32, %rsi
    dec %rcx
    jnz .main_loop
    
    # Combine accumulators
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    
.handle_remainder:
    mov %rdi, %rcx
    and $3, %rcx        # rcx = n % 4
    
    cmp $0, %rcx
    je .sqrt_step
    
.remainder_loop:
    movsd (%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm0
    
    add $8, %rsi
    dec %rcx
    jnz .remainder_loop
    
.sqrt_step:
    sqrtsd %xmm0, %xmm0
    ret
