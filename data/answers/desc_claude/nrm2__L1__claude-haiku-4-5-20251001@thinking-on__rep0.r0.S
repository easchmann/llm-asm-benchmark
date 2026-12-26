.global nrm2
nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    #
    # Return: xmm0 (double, the Euclidean norm of x)
    
    mov %rdi, %rax           # rax = n
    xor %rcx, %rcx           # rcx = i = 0 (index)
    xorpd %xmm0, %xmm0       # xmm0 = 0.0 (scalar accumulator)
    
    # Try AVX2 path (4 elements at a time)
    cmp $4, %rax
    jl .sse2_path
    
    # AVX2 loop: process 4 doubles at a time
    vpxor %ymm1, %ymm1, %ymm1      # ymm1 = 0
    mov %rax, %rdx
    shr $2, %rdx                   # rdx = n / 4
    
.avx2_loop:
    vmovupd (%rsi, %rcx, 8), %ymm2  # Load 4 doubles from x[i..i+3]
    vmulpd %ymm2, %ymm2, %ymm2      # Square them
    vaddpd %ymm2, %ymm1, %ymm1      # Accumulate
    add $4, %rcx                    # i += 4
    dec %rdx
    jnz .avx2_loop
    
    # Horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = upper 128 bits of ymm1
    vaddpd %xmm1, %xmm2, %xmm2      # xmm2 = [a+c, b+d]
    movapd %xmm2, %xmm3
    shufpd $3, %xmm3, %xmm3         # xmm3 = [b+d, b+d]
    addsd %xmm3, %xmm2              # xmm2[0:63] = sum of 4
    movsd %xmm2, %xmm0              # Move to return register
    
    jmp .scalar_tail
    
.sse2_path:
    # SSE2 path (2 elements at a time)
    cmp $2, %rax
    jl .scalar_tail
    
    xorpd %xmm1, %xmm1              # xmm1 = 0
    mov %rax, %rdx
    shr $1, %rdx                    # rdx = n / 2
    
.sse2_loop:
    movupd (%rsi, %rcx, 8), %xmm2   # Load 2 doubles
    mulpd %xmm2, %xmm2              # Square them
    addpd %xmm2, %xmm1              # Accumulate
    add $2, %rcx                    # i += 2
    dec %rdx
    jnz .sse2_loop
    
    # Horizontal sum of xmm1 into xmm0
    movapd %xmm1, %xmm2
    shufpd $3, %xmm2, %xmm2         # xmm2 = [b, b]
    addsd %xmm2, %xmm1              # xmm1[0:63] = a + b
    movsd %xmm1, %xmm0              # Move to return register
    
.scalar_tail:
    # Process remaining elements
    cmp %rcx, %rdi
    jle .do_sqrt
    
.scalar_loop:
    movsd (%rsi, %rcx, 8), %xmm1    # Load x[i]
    mulsd %xmm1, %xmm1              # x[i]²
    addsd %xmm1, %xmm0              # Add to accumulator
    inc %rcx
    cmp %rcx, %rdi
    jne .scalar_loop
    
.do_sqrt:
    sqrtsd %xmm0, %xmm0             # sqrt(sum)
    ret
