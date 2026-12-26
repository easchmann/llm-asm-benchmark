.globl dot
.type dot, @function
dot:
    # rdi = n (long) - number of elements
    # rsi = x (const double*) - pointer to first array
    # rdx = y (const double*) - pointer to second array
    # Return value in xmm0 (double)
    
    test %rdi, %rdi
    jle .Lzero_result
    
    xorpd %xmm0, %xmm0  # Initialize accumulator to 0.0
    
    cmp $4, %rdi
    jl .Lscalar_loop
    
    # Process n/4 iterations with AVX2 (4 doubles per iteration)
    mov %rdi, %rcx
    shr $2, %rcx        # rcx = n / 4
    
.Lavx2_loop:
    vmovupd (%rsi), %ymm1   # Load 4 doubles from x
    vmovupd (%rdx), %ymm2   # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1     # Multiply element-wise
    vaddpd %ymm1, %ymm0, %ymm0     # Add products to accumulator
    
    add $32, %rsi       # Move to next 4 doubles in x
    add $32, %rdx       # Move to next 4 doubles in y
    dec %rcx
    jnz .Lavx2_loop
    
    # Horizontal sum to combine the 4 accumulated values in ymm0
    vextractf128 $1, %ymm0, %xmm1  # Extract high 128 bits to xmm1
    addpd %xmm1, %xmm0  # Add: xmm0 = [a+c, b+d]
    
    # Sum the two remaining values in xmm0
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1    # Shift right by 8 bytes
    addsd %xmm1, %xmm0  # Final sum: xmm0 = (a+c) + (b+d)
    
    # Handle remaining n%4 elements
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Ldone
    
.Lscalar_cleanup:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_cleanup
    
    jmp .Ldone

.Lscalar_loop:
    mov %rdi, %rcx
    
.Lscalar_loop_body:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop_body
    
    jmp .Ldone

.Lzero_result:
    xorpd %xmm0, %xmm0

.Ldone:
    vzeroupper
    ret
