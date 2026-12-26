.globl nrm2
.text
.align 16

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # return value in xmm0 (double)
    
    # Handle n == 0 case (though spec says n >= 1)
    testq %rdi, %rdi
    jz .return_zero
    
    # Use AVX2 for vectorized computation when possible
    # We'll compute sum of squares using SIMD
    
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator for sum of squares (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1  # secondary accumulator for better ILP
    
    movq %rdi, %rax              # rax = n
    shrq $3, %rax                # rax = n / 8 (process 8 doubles at a time with 2 ymm regs)
    
    testq %rax, %rax
    jz .handle_remainder
    
.loop_8:
    # Load 4 doubles into ymm2 and 4 doubles into ymm3
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    
    # Multiply by themselves and add to accumulators
    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3
    
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    
    addq $64, %rsi               # move to next 8 doubles
    decq %rax
    jnz .loop_8
    
.handle_remainder:
    # Add the two accumulators together
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Handle remaining elements (0-7)
    movq %rdi, %rax
    andq $7, %rax                # rax = n % 8
    
    testq %rax, %rax
    jz .sum_horizontal
    
    # Process 4 at a time if we have at least 4
    cmpq $4, %rax
    jl .remainder_less_4
    
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    addq $32, %rsi
    subq $4, %rax
    testq %rax, %rax
    jz .sum_horizontal
    
.remainder_less_4:
    # Handle 1-3 remaining elements
    vxorpd %xmm1, %xmm1, %xmm1
    
    cmpq $1, %rax
    jl .sum_horizontal
    je .add_one
    
    cmpq $2, %rax
    je .add_two
    
    # Handle 3 elements
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    jmp .add_scalar
    
.add_two:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    jmp .add_scalar
    
.add_one:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    
.add_scalar:
    # Convert xmm1 to scalar and add to ymm0
    vcvtsd2sd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
.sum_horizontal:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal sum of xmm0
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
    
.return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
