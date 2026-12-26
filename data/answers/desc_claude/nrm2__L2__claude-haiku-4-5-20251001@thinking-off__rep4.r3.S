.globl nrm2
.text
.align 16

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # return value in xmm0 (double)
    
    # Use AVX2 for vectorized computation
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator for sum of squares
    vxorpd %ymm1, %ymm1, %ymm1  # secondary accumulator for ILP
    
    movq %rdi, %rax              # rax = n
    shrq $3, %rax                # rax = n / 8 (process 8 doubles at a time)
    
    testq %rax, %rax
    jz .handle_remainder
    
.loop_8:
    # Load 4 doubles into ymm2 and 4 doubles into ymm3
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    
    # Square them
    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3
    
    # Add to accumulators
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    
    addq $64, %rsi               # move to next 8 doubles
    decq %rax
    jnz .loop_8
    
.handle_remainder:
    # Combine the two main accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Handle remaining elements (0-7)
    movq %rdi, %rax
    andq $7, %rax                # rax = n % 8
    
    testq %rax, %rax
    jz .sum_horizontal
    
    # Process remaining elements one by one (simpler and correct)
    vxorpd %xmm2, %xmm2, %xmm2  # scalar accumulator
    
.remainder_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    addq $8, %rsi
    decq %rax
    jnz .remainder_loop
    
    # Add the scalar remainder sum to ymm0
    vaddsd %xmm2, %xmm0, %xmm0
    
.sum_horizontal:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal sum of xmm0 (sum of 2 doubles)
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
