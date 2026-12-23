.globl dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return value in xmm0 (double)
    
    # Initialize accumulator for 4 doubles
    vpxor %ymm0, %ymm0, %ymm0
    
    # Calculate number of full iterations of 4 doubles
    mov %rdi, %rax
    shr $2, %rax              # rax = n / 4
    
    test %rax, %rax
    jz .L_scalar_loop
    
.L_avx2_loop:
    # Load 4 doubles from x into ymm1
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y into ymm2
    vmovupd (%rdx), %ymm2
    
    # Multiply: ymm1 = x[i] * y[i] for 4 elements
    vmulpd %ymm1, %ymm2, %ymm1
    # Accumulate: ymm0 = ymm0 + ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Advance pointers by 32 bytes (4 * 8)
    add $32, %rsi
    add $32, %rdx
    
    # Decrement loop counter
    dec %rax
    jnz .L_avx2_loop
    
    # Horizontal sum: reduce 4 doubles in ymm0 to 1 double in xmm0
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Now add the 2 doubles in xmm0 together
    # Shuffle to get the high element in position 0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Handle remaining elements (n % 4)
    and $3, %rdi
    jz .L_done
    
.L_scalar_loop:
    # Load one double from x and y
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    
    # Multiply and add to accumulator
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # Advance pointers
    add $8, %rsi
    add $8, %rdx
    
    # Decrement counter
    dec %rdi
    jnz .L_scalar_loop
    
.L_done:
    # Clear upper bits of ymm0 to avoid penalties
    vzeroupper
    
    ret

.size dot, .-dot
