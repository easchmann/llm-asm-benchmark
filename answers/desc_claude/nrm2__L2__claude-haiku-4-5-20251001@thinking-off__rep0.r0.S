.globl nrm2

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # return value in xmm0 (double)
    
    # Handle edge case: n < 1 (shouldn't happen per spec, but be safe)
    cmp $0, %rdi
    jle .L_return_zero
    
    # Use AVX2 for vectorized computation
    # We'll accumulate sum of squares in ymm0
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0 (accumulator for sum of squares)
    
    # Process 4 doubles at a time (256-bit / 64-bit = 4)
    mov %rdi, %rax                # rax = n
    shr $2, %rax                  # rax = n / 4 (number of 4-element blocks)
    
    # Main loop for 4-element blocks
    test %rax, %rax
    jz .L_remainder
    
.L_loop_4:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1         # ymm1 = [x[0], x[1], x[2], x[3]]
    
    # Multiply by itself and add to accumulator
    vfmadd231pd %ymm1, %ymm1, %ymm0  # ymm0 += ymm1 * ymm1
    
    add $32, %rsi                 # move to next 4 elements (4 * 8 bytes)
    dec %rax
    jnz .L_loop_4
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax                  # rax = n % 4
    
    test %rax, %rax
    jz .L_sum_ymm0
    
    # Process remaining 1-3 elements
    cmp $1, %rax
    je .L_rem_1
    cmp $2, %rax
    je .L_rem_2
    # else: 3 remaining
    
.L_rem_3:
    vmovsd (%rsi), %xmm1          # load x[i]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    vmovsd 8(%rsi), %xmm1         # load x[i+1]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    vmovsd 16(%rsi), %xmm1        # load x[i+2]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    jmp .L_sum_ymm0
    
.L_rem_2:
    vmovsd (%rsi), %xmm1          # load x[i]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    vmovsd 8(%rsi), %xmm1         # load x[i+1]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    jmp .L_sum_ymm0
    
.L_rem_1:
    vmovsd (%rsi), %xmm1          # load x[i]
    vfmadd231sd %xmm1, %xmm1, %xmm0
    
.L_sum_ymm0:
    # Sum the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = upper 128 bits of ymm0
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = lower + upper
    
    # Sum the 2 doubles in xmm0
    vpermilpd $1, %xmm0, %xmm1   # xmm1 = [xmm0[1], xmm0[0]]
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0[0] += xmm0[1]
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper                     # clear upper half of ymm registers
    ret
    
.L_return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
