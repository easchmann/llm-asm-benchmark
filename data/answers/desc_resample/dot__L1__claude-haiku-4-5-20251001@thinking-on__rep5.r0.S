.text
.globl dot

dot:
    # rdi = n (length)
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    # Return value: xmm0 (double)
    
    # Initialize 4 scalar accumulators in xmm0-xmm3
    vxorsd %xmm0, %xmm0, %xmm0  # accumulator 0
    vxorsd %xmm1, %xmm1, %xmm1  # accumulator 1
    vxorsd %xmm2, %xmm2, %xmm2  # accumulator 2
    vxorsd %xmm3, %xmm3, %xmm3  # accumulator 3
    
    # Calculate number of 4-element groups
    mov %rdi, %rax
    shr $2, %rax               # rax = n / 4
    
    cmp $0, %rax
    je .handle_remainder
    
.loop_4:
    # Process 4 elements per iteration (8 bytes each = 32 bytes total)
    vmovsd (%rsi), %xmm4       # load x[0]
    vmulsd (%rdx), %xmm4, %xmm4  # multiply with y[0]
    vaddsd %xmm4, %xmm0, %xmm0  # accumulate in xmm0
    
    vmovsd 8(%rsi), %xmm4      # load x[1]
    vmulsd 8(%rdx), %xmm4, %xmm4  # multiply with y[1]
    vaddsd %xmm4, %xmm1, %xmm1  # accumulate in xmm1
    
    vmovsd 16(%rsi), %xmm4     # load x[2]
    vmulsd 16(%rdx), %xmm4, %xmm4  # multiply with y[2]
    vaddsd %xmm4, %xmm2, %xmm2  # accumulate in xmm2
    
    vmovsd 24(%rsi), %xmm4     # load x[3]
    vmulsd 24(%rdx), %xmm4, %xmm4  # multiply with y[3]
    vaddsd %xmm4, %xmm3, %xmm3  # accumulate in xmm3
    
    add $32, %rsi
    add $32, %rdx
    
    sub $1, %rax
    jnz .loop_4
    
    # Combine the 4 accumulators
    vaddsd %xmm1, %xmm0, %xmm0  # xmm0 += xmm1
    vaddsd %xmm2, %xmm0, %xmm0  # xmm0 += xmm2
    vaddsd %xmm3, %xmm0, %xmm0  # xmm0 += xmm3
    
.handle_remainder:
    and $3, %rdi               # rdi = n % 4
    jz .done
    
    xor %rax, %rax             # i = 0
    
.loop_remainder:
    vmovsd (%rsi,%rax,8), %xmm4  # load x[i]
    vmulsd (%rdx,%rax,8), %xmm4, %xmm4  # multiply with y[i]
    vaddsd %xmm4, %xmm0, %xmm0  # accumulate result
    
    add $1, %rax
    cmp %rdi, %rax
    jl .loop_remainder
    
.done:
    ret
