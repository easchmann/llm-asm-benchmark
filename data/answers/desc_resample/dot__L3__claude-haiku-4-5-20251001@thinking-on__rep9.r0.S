.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0 (System V calling convention)
    
    vxorpd %ymm0, %ymm0, %ymm0  # Vector accumulator for 4 doubles
    vxorpd %xmm3, %xmm3, %xmm3  # Scalar accumulator for remainder
    
    # Calculate number of 4-element iterations
    mov %rdi, %rcx
    shr $2, %rcx  # rcx = n / 4
    
    test %rcx, %rcx
    jz .remainder
    
.vector_loop:
    # Process 4 doubles at a time using AVX
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm2  # Multiply elements
    vaddpd %ymm2, %ymm0, %ymm0  # Add to accumulator
    
    add $32, %rsi               # Move to next 4 doubles in x
    add $32, %rdx               # Move to next 4 doubles in y
    
    dec %rcx
    jnz .vector_loop
    
.remainder:
    # Process remaining elements (0-3)
    and $3, %rdi  # rdi = n % 4
    
    xor %rax, %rax
    
.scalar_loop:
    cmp %rax, %rdi
    je .finish
    
    movsd (%rsi,%rax,8), %xmm1  # Load scalar from x
    movsd (%rdx,%rax,8), %xmm2  # Load scalar from y
    mulsd %xmm1, %xmm2          # Multiply
    addsd %xmm2, %xmm3          # Add to scalar accumulator
    
    inc %rax
    jmp .scalar_loop
    
.finish:
    # Reduce vector accumulator from 4 doubles to 1
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits [d2, d3]
    vaddpd %xmm1, %xmm0, %xmm0     # Add to lower: [d0+d2, d1+d3]
    
    # Horizontal add: sum the two doubles in xmm0
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1  # Shuffle to get [d1+d3, d0+d2]
    addsd %xmm1, %xmm0       # Add: d0+d2 + d1+d3
    
    # Add scalar accumulator
    addsd %xmm3, %xmm0
    
    # Clear upper bits of YMM registers for compatibility
    vzeroupper
    
    ret
