.globl nrm2

.text
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # returns result in xmm0
    
    # Handle n <= 0 (though spec says n >= 1)
    cmp $0, %rdi
    jle .L_return_zero
    
    vxorpd %xmm0, %xmm0, %xmm0    # xmm0 = 0.0 (accumulator)
    
    # Check if we can use AVX2 (process 4 doubles at a time)
    cmp $4, %rdi
    jl .L_scalar_loop
    
    vxorpd %xmm1, %xmm1, %xmm1    # xmm1 = 0.0 (accumulator for AVX2)
    mov %rdi, %rax
    shr $2, %rax                   # rax = n / 4
    
.L_avx2_loop:
    vmovupd (%rsi), %ymm2          # Load 4 doubles
    vfmadd231pd %ymm2, %ymm2, %ymm1  # ymm1 += ymm2 * ymm2
    
    add $32, %rsi                  # Move pointer by 4 doubles (32 bytes)
    dec %rax
    jnz .L_avx2_loop
    
    # Reduce AVX2 accumulator to scalar
    vextractf128 $1, %ymm1, %xmm2  # Extract high 128 bits
    vaddpd %xmm1, %xmm2, %xmm2     # Add low and high parts
    vhaddpd %xmm2, %xmm2, %xmm2    # Horizontal add
    vaddsd %xmm2, %xmm0, %xmm0     # Add to main accumulator
    
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax                   # rax = n % 4
    jz .L_compute_sqrt
    
.L_scalar_loop:
    movsd (%rsi), %xmm2            # Load one double
    mulsd %xmm2, %xmm2             # Square it
    addsd %xmm2, %xmm0             # Add to accumulator
    
    add $8, %rsi
    dec %rax
    jnz .L_scalar_loop
    
.L_compute_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # xmm0 = sqrt(xmm0)
    ret
    
.L_return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
