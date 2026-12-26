.globl nrm2
.type nrm2, @function
nrm2:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (pointer to double array)
    
    # Initialize accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Compute vector loop count: n / 4
    mov %rdi, %rcx
    shr $2, %rcx          # rcx = n >> 2
    
    # Compute remainder: n % 4
    mov %rdi, %rdx
    and $3, %rdx          # rdx = n & 3
    
    # If no full vectors, skip main loop
    test %rcx, %rcx
    jz .scalar_loop
    
    # Main AVX loop - process 4 doubles per iteration
.Lmain_loop:
    vmovupd (%rsi), %ymm1   # Load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1  # Square each
    vaddpd %ymm0, %ymm1, %ymm0  # Accumulate
    add $32, %rsi           # Advance by 32 bytes (4 doubles)
    dec %rcx
    jnz .Lmain_loop
    
    # Horizontal reduction of ymm0 (sum = ymm0[0]+[1]+[2]+[3])
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = upper 128 bits
    vaddpd %xmm2, %xmm0, %xmm0      # xmm0 = lower + upper (2 lanes)
    vpermilpd $0b01, %xmm0, %xmm2   # xmm2 = high 64 bits of xmm0
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0 = total sum (low 64 bits)
    
    # Handle remainder
    test %rdx, %rdx
    jz .sqrt_result        # If no remainder, go to sqrt
    
.scalar_loop:
    vmovsd (%rsi), %xmm1    # Load one double
    vmulsd %xmm1, %xmm1, %xmm1  # Square it
    vaddsd %xmm1, %xmm0, %xmm0  # Add to accumulator
    add $8, %rsi            # Advance by 8 bytes
    dec %rdx
    jnz .scalar_loop
    
.sqrt_result:
    vsqrtsd %xmm0, %xmm0, %xmm0  # Square root of sum
    ret
.size nrm2, .-nrm2
