.globl dot
.type dot, @function
dot:
    # Arguments: rdi=n, rsi=x, rdx=y
    # Return value: xmm0 (double)
    
    test %rdi, %rdi
    jle .L_error
    
    xor %r8, %r8           # i = 0
    
    # Check if we can use AVX2 (need at least 4 elements)
    cmp $4, %rdi
    jl .L_start_scalar
    
    # Initialize YMM accumulator for vectorized processing
    vxorpd %ymm0, %ymm0, %ymm0
    
.L_loop_avx2:
    # Check if we can process 4 more elements
    lea 4(%r8), %r9
    cmp %r9, %rdi
    jl .L_avx2_done
    
    # Load 4 doubles from x and y, multiply, and accumulate
    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %r8
    jmp .L_loop_avx2
    
.L_avx2_done:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Check for remaining elements
    cmp %r8, %rdi
    je .L_done
    jmp .L_loop_scalar
    
.L_start_scalar:
    # Initialize XMM accumulator for scalar processing
    vxorpd %xmm0, %xmm0, %xmm0
    
.L_loop_scalar:
    cmp %r8, %rdi
    jle .L_done
    
    movsd (%rsi,%r8,8), %xmm1
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    inc %r8
    jmp .L_loop_scalar
    
.L_done:
    ret
    
.L_error:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
