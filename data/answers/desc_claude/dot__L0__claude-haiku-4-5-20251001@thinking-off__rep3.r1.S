.globl dot
.type dot, @function
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0 (double)
    
    xorpd %xmm0, %xmm0      # s = 0.0 (clear xmm0)
    test %rdi, %rdi         # check if n <= 0
    jle .L_end
    
    # Check if we can use AVX2 (4 doubles at a time)
    cmp $4, %rdi
    jl .L_scalar_only
    
    # Initialize accumulators for 4 parallel sums
    vxorpd %ymm0, %ymm0, %ymm0   # sum0 = 0.0 (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1   # sum1 = 0.0 (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2   # sum2 = 0.0 (4 doubles)
    vxorpd %ymm3, %ymm3, %ymm3   # sum3 = 0.0 (4 doubles)
    
    # Process 16 elements at a time (using four ymm registers)
    mov %rdi, %rax
    shr $4, %rax            # rax = n / 16
    test %rax, %rax
    jz .L_remaining_avx2
    
.L_avx2_loop:
    # Load and process first 4 doubles
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Load and process next 4 doubles
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    
    # Load and process next 4 doubles
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    
    # Load and process last 4 doubles
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    
    add $128, %rsi
    add $128, %rdx
    dec %rax
    jnz .L_avx2_loop
    
    # Add all accumulators together
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    
    # Horizontal sum of ymm0 (4 doubles -> 1 double)
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    # Now sum the two doubles in xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    
    # Handle remaining elements
    mov %rdi, %rax
    and $15, %rax           # rax = n % 16
    test %rax, %rax
    jz .L_end_vzeroupper
    
.L_remaining_scalar:
    # Process remaining elements one by one
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .L_remaining_scalar
    
    jmp .L_end_vzeroupper
    
.L_remaining_avx2:
    # Handle remaining from initial check
    mov %rdi, %rax
    and $15, %rax
    test %rax, %rax
    jz .L_end
    
.L_remaining_avx2_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .L_remaining_avx2_loop
    
    jmp .L_end
    
.L_scalar_only:
    xorpd %xmm0, %xmm0
    
.L_scalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop
    
.L_end_vzeroupper:
    vzeroupper
    
.L_end:
    ret
