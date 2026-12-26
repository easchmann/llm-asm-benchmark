.globl dot
.type dot, @function
dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Use xmm0 for accumulating result
    xorps %xmm0, %xmm0
    
    # Check if n >= 4 (to allow AVX vectorization)
    cmp $4, %rdi
    jl .Lscalar_loop
    
    # Zero accumulators for better ILP
    vxorpd %ymm1, %ymm1, %ymm1    # Partial sum 1
    vxorpd %ymm2, %ymm2, %ymm2    # Partial sum 2
    
    # Compute number of 4-element blocks
    mov %rdi, %rax
    and $-4, %rax                   # Round down to multiple of 4
    xor %r8, %r8                    # Loop counter (0-based index)
    
.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%r8,8), %ymm3
    vmovupd (%rdx,%r8,8), %ymm4
    
    # Multiply and accumulate into ymm1
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    
    # Load next 4 elements
    vmovupd 32(%rsi,%r8,8), %ymm3
    vmovupd 32(%rdx,%r8,8), %ymm4
    
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    # Advance by 8 elements
    add $8, %r8
    cmp %rax, %r8
    jl .Lvector_loop
    
    # Combine the 2 accumulators
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Reduce ymm1 to scalar: add upper half to lower
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    
    # Add to result
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Handle remainder (n % 4)
    mov %rdi, %rcx
    and $3, %rcx                    # rcx = n % 4
    jz .Ldone
    
    # Process remaining elements
.Lscalar_loop:
    movsd (%rsi,%r8,8), %xmm1
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    dec %rcx
    jnz .Lscalar_loop
    
.Ldone:
    # Result is already in xmm0
    ret
.size dot, .-dot
