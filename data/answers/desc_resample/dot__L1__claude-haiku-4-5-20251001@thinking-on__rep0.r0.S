.globl dot
dot:
    # rdi = n (count of doubles)
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    # Return value in xmm0
    
    cmp $4, %rdi
    jl .scalar_only
    
    # AVX2 vectorized path: process 4 doubles at a time
    vxorpd %ymm0, %ymm0, %ymm0    # Accumulator = 0
    mov %rdi, %rcx
    shr $2, %rcx                  # Count of 4-element chunks
    
.avx2_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles from x
    vmovupd (%rdx), %ymm2         # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1    # Multiply element-wise
    vaddpd %ymm0, %ymm1, %ymm0    # Accumulate
    
    add $32, %rsi                 # Next 4 doubles
    add $32, %rdx
    dec %rcx
    jnz .avx2_loop
    
    # Reduce ymm0 (4 doubles) to single double in xmm0
    vextractf128 $1, %ymm0, %xmm1 # Extract upper 128 bits
    addpd %xmm1, %xmm0            # Combine: xmm0 = [sum23, sum01]
    
    # Horizontal sum: add the two 64-bit elements
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm0       # Shuffle to [sum01, sum23]
    addsd %xmm1, %xmm0            # Add low elements
    
    # Process remaining 1-3 elements
    mov %rdi, %rcx
    and $3, %rcx
    
.remainder_loop:
    test %rcx, %rcx
    jz .finish
    
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .remainder_loop
    
.finish:
    vzeroupper
    ret
    
.scalar_only:
    # Scalar path for n < 4
    xorpd %xmm0, %xmm0
    test %rdi, %rdi
    jz .done
    
.scalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .scalar_loop
    
.done:
    ret
