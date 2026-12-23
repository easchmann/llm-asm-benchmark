.globl dot
.type dot, @function
dot:
    # rdi = n
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    # return in xmm0 (double)
    
    # Handle edge case
    test %rdi, %rdi
    jz .L_zero_result
    
    # Check if n >= 4 to use AVX2
    cmp $4, %rdi
    jl .L_scalar_only
    
    # Use AVX2 for vectorization
    vxorpd %ymm0, %ymm0, %ymm0  # sum vector = 0
    xor %rcx, %rcx              # i = 0
    
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4 (number of complete blocks)
    
.L_avx2_loop:
    test %rax, %rax
    jz .L_avx2_sum
    
    # Load and multiply
    vmovupd (%rsi,%rcx,8), %ymm1  # ymm1 = x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2  # ymm2 = y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm1    # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0    # sum += ymm1
    
    add $4, %rcx
    dec %rax
    jmp .L_avx2_loop
    
.L_avx2_sum:
    # Horizontal sum of ymm0 to get a single double in xmm0
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = [a+c, b+d]
    
    # Add the two elements of xmm0
    movhlps %xmm0, %xmm1          # xmm1[0] = xmm0[1]
    addsd %xmm1, %xmm0            # xmm0[0] += xmm1[0]
    
    # Clear upper bits
    vzeroupper
    
    # Handle remaining elements
    mov %rdi, %rax
    and $3, %rax                  # rax = n % 4
    test %rax, %rax
    jz .L_end
    
.L_scalar_remaining:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    dec %rax
    jnz .L_scalar_remaining
    
    jmp .L_end

.L_scalar_only:
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.L_scalar_loop:
    cmp %rdi, %rcx
    jge .L_end
    
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_scalar_loop

.L_zero_result:
    xorpd %xmm0, %xmm0

.L_end:
    ret

.size dot, .-dot
