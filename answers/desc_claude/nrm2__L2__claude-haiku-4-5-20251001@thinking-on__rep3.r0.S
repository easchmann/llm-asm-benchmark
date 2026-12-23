.globl nrm2
.align 16
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # Return value in xmm0 (double)
    
    # Initialize scalar accumulator
    xorpd %xmm0, %xmm0
    
    # Check if we have at least 4 elements for AVX2
    cmp $4, %rdi
    jl .scalar_only
    
    # Initialize vector accumulator for AVX2
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Process 4 doubles at a time using AVX2
    mov %rdi, %rax      # Copy n to rax
    shr $2, %rax        # rax = n / 4 (number of 4-element chunks)
    
.avx2_loop:
    vmovupd (%rsi), %ymm2       # Load 4 doubles
    vmulpd %ymm2, %ymm2, %ymm2  # Square them
    vaddpd %ymm2, %ymm1, %ymm1  # Add to vector sum
    
    add $32, %rsi       # Move pointer by 4 doubles (32 bytes)
    dec %rax
    jnz .avx2_loop
    
    # Reduce vector sum to scalar
    # ymm1 = [a, b, c, d] -> xmm0 = a+b+c+d
    vextractf128 $1, %ymm1, %xmm2   # Extract high 128 bits: [c, d]
    addpd %xmm1, %xmm2              # Add low and high: [a+c, b+d]
    vhaddpd %xmm2, %xmm2, %xmm2     # Horizontal add: [a+b+c+d, ...]
    movsd %xmm2, %xmm0              # Move result to xmm0
    
    # Calculate remaining elements: n % 4
    and $3, %rdi
    
.scalar_only:
    # Process remaining 0-3 elements one by one
    test %rdi, %rdi
    jz .done
    
.scalar_loop:
    movsd (%rsi), %xmm2    # Load one double
    mulsd %xmm2, %xmm2    # Square it
    addsd %xmm2, %xmm0    # Add to sum
    
    add $8, %rsi
    dec %rdi
    jnz .scalar_loop
    
.done:
    # Take square root of the sum
    sqrtsd %xmm0, %xmm0
    ret
