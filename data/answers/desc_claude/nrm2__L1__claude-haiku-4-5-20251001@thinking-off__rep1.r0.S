.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    
    # Use AVX2 for vectorized computation
    # We'll compute sum of squares using 4 doubles at a time (256-bit)
    
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0 (accumulator for sum of squares)
    
    cmp $0, %rdi                   # Check if n <= 0
    jle .L_scalar_done
    
    mov %rdi, %rax                 # rax = n
    and $-4, %rax                  # rax = (n / 4) * 4 (number of elements to process in groups of 4)
    
    test %rax, %rax
    jz .L_scalar_loop              # If no full groups of 4, go to scalar loop
    
    xor %rcx, %rcx                 # rcx = loop counter for 4-element groups
    
.L_vector_loop:
    # Load 4 doubles (32 bytes)
    vmovapd (%rsi, %rcx, 8), %ymm1
    
    # Multiply each element by itself
    vmulpd %ymm1, %ymm1, %ymm1
    
    # Add to accumulator
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rcx                   # Increment counter by 4
    cmp %rax, %rcx
    jl .L_vector_loop
    
    # Horizontal sum of ymm0
    # ymm0 = [a, b, c, d]
    # Extract upper 128 bits, add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # xmm0 = [a+c, b+d]
    # Shuffle and add
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1
    addpd %xmm1, %xmm0
    
    # xmm0[0] now contains the sum, but we need to continue with scalar elements
    # Convert back to ymm0 for potential further processing
    vxorpd %ymm2, %ymm2, %ymm2
    vcvtsd2sd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, -8(%rsp)
    vmovsd -8(%rsp), %xmm0
    
.L_scalar_loop:
    # Process remaining elements (n % 4)
    cmp %rax, %rdi
    jle .L_sqrt
    
    mov %rax, %rcx                 # rcx = number of processed elements
    
.L_scalar_loop_body:
    vmovsd (%rsi, %rcx, 8), %xmm1  # Load one double
    vmulsd %xmm1, %xmm1, %xmm1     # Square it
    vaddsd %xmm1, %xmm0, %xmm0     # Add to accumulator
    
    inc %rcx
    cmp %rdi, %rcx
    jl .L_scalar_loop_body
    
.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # Take square root
    ret
    
.L_scalar_done:
    vxorpd %xmm0, %xmm0, %xmm0     # Return 0.0
    ret
