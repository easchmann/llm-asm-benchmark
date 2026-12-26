.section .text
.align 16
.globl axpy
.type axpy, @function
axpy:
    /* 
     * void axpy(long n, double a, const double *x, double *y)
     * Registers (System V AMD64 ABI):
     *   rdi = n (length)
     *   xmm0 = a (scalar)
     *   rsi = x (input vector)
     *   rdx = y (output vector)
     */
    
    testq %rdi, %rdi          # Check if n <= 0
    jle .Lexit                # If n <= 0, return
    
    vbroadcastsd %xmm0, %ymm0 # Broadcast scalar 'a' to all 4 lanes of ymm0
    
    xorq %rax, %rax           # Loop index i = 0
    movq %rdi, %r8            # Copy n to r8 for remainder handling
    shrq $3, %rdi             # n_vec = n / 8 (number of 4-element AVX iterations)
    jz .Lremainder            # If n < 8, skip vector loop
    
    .align 16
.Lvector_loop:
    # Load 4 elements from x (32 bytes)
    vmovupd (%rsi,%rax,8), %ymm1
    # Load 4 elements from y (32 bytes)
    vmovupd (%rdx,%rax,8), %ymm2
    # ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd %ymm2, %ymm1, %ymm1
    # Store 4 elements to y
    vmovupd %ymm1, (%rdx,%rax,8)
    
    addq $4, %rax             # Increment index by 4
    decq %rdi                 # Decrement vector loop counter
    jnz .Lvector_loop
    
    # Process remaining elements (0-7 left)
    movq %r8, %rdi            # Restore original n
    andq $7, %rdi             # rem = n % 8
    cmpq $4, %rdi
    jl .Lscalar_loop          # If remainder < 4, go to scalar loop
    
    # Process 4 more elements with AVX
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq $4, %rax
    subq $4, %rdi             # rem -= 4
    
.Lscalar_loop:
    # Process remaining 0-3 elements with scalar instructions
    testq %rdi, %rdi
    jz .Lexit
    
    .align 4
.Lscalar:
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rax,8)
    addq $1, %rax
    decq %rdi
    jnz .Lscalar
    
.Lremainder:
    # Handle case where n < 8 (original n in r8)
    movq %r8, %rdi
    xorq %rax, %rax
    jmp .Lscalar_loop
    
.Lexit:
    vzeroupper                # Clear upper YMM state for ABI compatibility
    ret

.size axpy, .-axpy
