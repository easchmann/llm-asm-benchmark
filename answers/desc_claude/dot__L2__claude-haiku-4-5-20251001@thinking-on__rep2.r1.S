.section .text
.globl dot

dot:
    # System V AMD64 ABI:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # rdx = y (pointer to array of doubles)
    # Return value: xmm0 (double)
    
    vxorpd %xmm0, %xmm0, %xmm0    # result = 0.0
    xor %rcx, %rcx                 # element counter = 0
    
    # Check if we have at least 4 elements
    cmp $4, %rdi
    jl .sse2_only
    
    # Process 4 doubles at a time using AVX2
    vxorpd %ymm1, %ymm1, %ymm1    # ymm1 accumulator = 0.0
    
.avx2_loop:
    # Check if we have at least 4 more elements
    lea 4(%rcx), %rax
    cmp %rax, %rdi
    jl .avx2_cleanup
    
    # Load x[rcx:rcx+4] and y[rcx:rcx+4]
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmovupd (%rdx, %rcx, 8), %ymm3
    
    # Multiply and accumulate
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    
    add $4, %rcx
    jmp .avx2_loop
    
.avx2_cleanup:
    # ymm1 = [d0, d1, d2, d3]
    # Extract upper 128 bits
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [d2, d3]
    # xmm1 = [d0, d1] (lower 128 bits implicit)
    # Add element-wise: [d0+d2, d1+d3]
    vaddpd %xmm2, %xmm1, %xmm1
    
    # Now reduce [d0+d2, d1+d3] to a scalar
    # Copy xmm1 to xmm2
    movapd %xmm1, %xmm2
    # Use unpckhpd to get [d1+d3, d1+d3]
    unpckhpd %xmm1, %xmm2
    # Add them together: xmm1[0] becomes d0+d2+d1+d3
    vaddpd %xmm2, %xmm1, %xmm1
    # Add the scalar result to xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    
.sse2_only:
    # Process 2 doubles at a time using SSE2
    cmp $2, %rdi
    jl .scalar_only
    
.sse2_loop:
    # Check if we have at least 2 more elements
    lea 2(%rcx), %rax
    cmp %rax, %rdi
    jl .scalar_only
    
    # Load x[rcx:rcx+2] and y[rcx:rcx+2]
    vmovupd (%rsi, %rcx, 8), %xmm2
    vmovupd (%rdx, %rcx, 8), %xmm3
    
    # Multiply and accumulate
    vmulpd %xmm2, %xmm3, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    
    add $2, %rcx
    jmp .sse2_loop
    
.scalar_only:
    # Process remaining single elements
    cmp %rcx, %rdi
    je .done
    
.scalar_loop:
    # Load x[rcx] and y[rcx]
    movsd (%rsi, %rcx, 8), %xmm2
    movsd (%rdx, %rcx, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    inc %rcx
    cmp %rcx, %rdi
    jne .scalar_loop
    
.done:
    ret
