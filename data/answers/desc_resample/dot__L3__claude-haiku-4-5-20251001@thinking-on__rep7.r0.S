.globl dot

dot:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # 
    # Return: xmm0 (double)
    
    # Check if n is less than 4
    cmp $4, %rdi
    jl .Lscalar_only
    
    # Use AVX2 for bulk computation
    vxorpd %ymm0, %ymm0, %ymm0  # Zero accumulator for 4 doubles
    
    mov %rdi, %rcx              # rcx = n
    shr $2, %rcx                # rcx = n / 4
    
.Lavx_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    
    add $32, %rsi               # Advance x pointer by 32 bytes (4 doubles)
    add $32, %rdx               # Advance y pointer by 32 bytes (4 doubles)
    
    dec %rcx
    jnz .Lavx_loop
    
    # Horizontal sum: reduce ymm0 to a single double in xmm0
    vextractf128 $1, %ymm0, %xmm1   # Extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # Add to lower 128 bits (now 2 doubles)
    
    # Permute and add to get the final sum
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Handle remaining elements (n mod 4)
    mov %rdi, %rcx
    and $3, %rcx
    jz .Ldone
    
    # Fall through to scalar loop for remainder
    
.Lscalar_loop:
    movsd (%rsi), %xmm1         # Load x[i]
    movsd (%rdx), %xmm2         # Load y[i]
    mulsd %xmm2, %xmm1          # Compute x[i] * y[i]
    addsd %xmm1, %xmm0          # Accumulate
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .Lscalar_loop
    
.Ldone:
    ret
    
.Lscalar_only:
    # Process all elements with scalar loop (when n < 4)
    vxorpd %xmm0, %xmm0, %xmm0  # Zero accumulator
    
    mov %rdi, %rcx              # rcx = n
    jmp .Lscalar_loop
