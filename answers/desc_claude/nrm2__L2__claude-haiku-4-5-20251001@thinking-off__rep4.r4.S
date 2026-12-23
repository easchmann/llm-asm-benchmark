.globl nrm2
.text
.align 16

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # return value in xmm0 (double)
    
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator for sum of squares
    vxorpd %ymm1, %ymm1, %ymm1  # secondary accumulator for ILP
    vxorpd %xmm2, %xmm2, %xmm2  # scalar accumulator for remainders
    
    movq %rdi, %rax              # rax = n
    shrq $3, %rax                # rax = n / 8 (process 8 doubles at a time)
    
    testq %rax, %rax
    jz .handle_remainder
    
.loop_8:
    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4
    
    vmulpd %ymm3, %ymm3, %ymm3
    vmulpd %ymm4, %ymm4, %ymm4
    
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    
    addq $64, %rsi
    decq %rax
    jnz .loop_8
    
.handle_remainder:
    # Handle remaining elements (0-7)
    movq %rdi, %rax
    andq $7, %rax                # rax = n % 8
    
    testq %rax, %rax
    jz .sum_accumulators
    
.remainder_loop:
    movsd (%rsi), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rsi
    decq %rax
    jnz .remainder_loop
    
.sum_accumulators:
    # Combine ymm0 and ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal sum of xmm0
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Add remainder accumulator
    vaddsd %xmm2, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
