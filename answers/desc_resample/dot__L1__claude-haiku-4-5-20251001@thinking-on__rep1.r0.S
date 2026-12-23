.globl dot
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array of doubles)
    # rdx = y (pointer to y array of doubles)
    # Return: xmm0 (result as double)
    
    xor %rax, %rax              # Initialize counter to 0
    cmp $4, %rdi                # Check if n < 4
    jl .L_scalar_init
    
    # Use AVX2 to process 4 doubles at a time
    vpxor %ymm0, %ymm0, %ymm0   # Initialize accumulator to 0
    
.L_avx2_loop:
    mov %rax, %r8               # r8 = current index
    add $4, %r8                 # r8 = current index + 4
    cmp %rdi, %r8               # Check if index + 4 > n
    jg .L_avx2_to_scalar        # If so, exit AVX2 loop
    
    # Load 4 elements from x and y
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rax                # Move to next group of 4
    jmp .L_avx2_loop
    
.L_avx2_to_scalar:
    # Horizontal reduction of ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    vzeroupper                  # Clear upper YMM bits
    jmp .L_scalar_check
    
.L_scalar_init:
    # Initialize accumulator to 0 for scalar-only path
    xorpd %xmm0, %xmm0
    
.L_scalar_check:
    # Process remaining elements (if any)
    cmp %rdi, %rax
    jge .L_done
    
.L_scalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    cmp %rdi, %rax
    jl .L_scalar_loop
    
.L_done:
    ret
