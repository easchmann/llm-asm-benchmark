.globl dot
.type dot, @function
dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Use xmm0 for accumulating result
    xorps %xmm0, %xmm0
    
    # Check if n >= 8 (to allow AVX2 vectorization)
    cmp $8, %rdi
    jl .Lscalar_loop
    
    # Zero 4 accumulators for better ILP
    vxorpd %ymm1, %ymm1, %ymm1    # Partial sum 1
    vxorpd %ymm2, %ymm2, %ymm2    # Partial sum 2
    vxorpd %ymm3, %ymm3, %ymm3    # Partial sum 3
    vxorpd %ymm4, %ymm4, %ymm4    # Partial sum 4
    
    # Compute number of 8-element blocks
    mov %rdi, %rax
    and $-8, %rax                   # Round down to multiple of 8
    xor %r8, %r8                    # Loop counter (0-based index)
    
.Lvector_loop:
    # Load 8 doubles from x and y
    vmovupd (%rsi,%r8,8), %ymm5
    vmovupd (%rdx,%r8,8), %ymm6
    
    # Multiply and accumulate into ymm1
    vmulpd %ymm6, %ymm5, %ymm7
    vaddpd %ymm7, %ymm1, %ymm1
    
    # Load next 8 elements
    vmovupd 32(%rsi,%r8,8), %ymm5
    vmovupd 32(%rdx,%r8,8), %ymm6
    
    vmulpd %ymm6, %ymm5, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2
    
    vmovupd 64(%rsi,%r8,8), %ymm5
    vmovupd 64(%rdx,%r8,8), %ymm6
    
    vmulpd %ymm6, %ymm5, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    
    vmovupd 96(%rsi,%r8,8), %ymm5
    vmovupd 96(%rdx,%r8,8), %ymm6
    
    vmulpd %ymm6, %ymm5, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    
    # Advance by 16 elements (4 vectors of 4 doubles each, but we do 4 at a time)
    add $16, %r8
    cmp %rax, %r8
    jl .Lvector_loop
    
    # Combine the 4 accumulators
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    
    # Reduce ymm1 to scalar: add upper half to lower
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    
    # Add to result (xmm0 starts at 0, but handle if n < 8)
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Handle remainder (n % 8)
    mov %rdi, %rcx
    and $7, %rcx                    # rcx = n % 8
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
