.globl nrm2
.text
.align 16

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # return value in xmm0 (double)
    
    # Handle n == 0 case (though spec says n >= 1)
    test rdi, rdi
    jz .return_zero
    
    # Use AVX2 for vectorized computation when possible
    # We'll compute sum of squares using SIMD
    
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator for sum of squares (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1  # secondary accumulator for better ILP
    
    mov rax, rdi                 # rax = n
    shr rax, 3                   # rax = n / 8 (process 8 doubles at a time with 2 ymm regs)
    
    test rax, rax
    jz .handle_remainder
    
.loop_8:
    # Load 4 doubles into ymm2 and 4 doubles into ymm3
    vmovupd 0(rsi), %ymm2
    vmovupd 32(rsi), %ymm3
    
    # Multiply by themselves and add to accumulators
    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3
    
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    
    add rsi, 64                  # move to next 8 doubles
    dec rax
    jnz .loop_8
    
.handle_remainder:
    # Add the two accumulators together
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Handle remaining elements (0-7)
    mov rax, rdi
    and rax, 7                   # rax = n % 8
    
    test rax, rax
    jz .sum_horizontal
    
    # Process 4 at a time if we have at least 4
    cmp rax, 4
    jl .remainder_less_4
    
    vmovupd 0(rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    add rsi, 32
    sub rax, 4
    test rax, rax
    jz .sum_horizontal
    
.remainder_less_4:
    # Handle 1-3 remaining elements
    vxorpd %xmm1, %xmm1, %xmm1
    
    cmp rax, 1
    jl .sum_horizontal
    je .add_one
    
    cmp rax, 2
    je .add_two
    
    # Handle 3 elements
    movsd 0(rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 8(rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 16(rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    jmp .add_scalar
    
.add_two:
    movsd 0(rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 8(rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    jmp .add_scalar
    
.add_one:
    movsd 0(rsi), %xmm1
    mulsd %xmm1, %xmm1
    
.add_scalar:
    # Convert xmm1 to scalar and add to ymm0
    vcvtsd2f64 %xmm1, %xmm1, %xmm1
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
