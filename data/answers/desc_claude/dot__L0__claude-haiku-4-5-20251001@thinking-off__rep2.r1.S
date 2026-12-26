.globl dot
.type dot, @function

dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    #
    # Return value in xmm0 (double)

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0     # ymm0 = [0.0, 0.0, 0.0, 0.0]
    xorpd %xmm1, %xmm1             # xmm1 = 0.0 (for scalar remainder)
    
    # Calculate number of complete groups of 4
    mov %rdi, %rax
    shr $2, %rax                    # rax = n / 4
    
    # Loop for processing 4 doubles at a time
    test %rax, %rax
    jz .Ldot_remainder
    
    xor %rcx, %rcx                  # rcx = iteration counter
    
.Ldot_loop_vec:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rcx,8), %ymm2    # ymm2 = x[i:i+4]
    vmovupd (%rdx,%rcx,8), %ymm3    # ymm3 = y[i:i+4]
    
    # Multiply and accumulate
    vmulpd %ymm3, %ymm2, %ymm2      # ymm2 = x[i:i+4] * y[i:i+4]
    vaddpd %ymm2, %ymm0, %ymm0      # ymm0 += ymm2
    
    # Next iteration
    add $4, %rcx
    cmp %rax, %rcx
    jl .Ldot_loop_vec
    
.Ldot_remainder:
    # Handle remaining elements (0-3 elements)
    # rcx = (n/4)*4
    mov %rdi, %rax
    and $3, %rax                    # rax = n % 4
    test %rax, %rax
    jz .Ldot_sum_vector
    
    # Process remaining scalar elements
.Ldot_scalar_loop:
    cmp %rdi, %rcx
    jge .Ldot_sum_vector
    
    movsd (%rsi,%rcx,8), %xmm2     # xmm2 = x[rcx]
    mulsd (%rdx,%rcx,8), %xmm2     # xmm2 *= y[rcx]
    addsd %xmm2, %xmm1             # xmm1 += xmm2
    
    inc %rcx
    jmp .Ldot_scalar_loop
    
.Ldot_sum_vector:
    # Sum the 4 doubles in ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = high 128 bits of ymm0
    vaddpd %xmm2, %xmm0, %xmm0     # xmm0 (low 128) += xmm2 (high 128)
    vpermilpd $1, %xmm0, %xmm2     # xmm2 = swapped pair within xmm0
    addsd %xmm2, %xmm0             # add the pair elements
    
    # Add scalar remainder accumulator
    addsd %xmm1, %xmm0
    
    vzeroupper
    ret
