.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # Returns: xmm0 = sqrt(sum of squares)
    
    vxorpd %ymm0, %ymm0, %ymm0    # Initialize sum to 0.0
    
    cmp $4, %rdi                  # Compare n with 4
    jl .scalar_only               # If n < 4, skip vector loop
    
    mov %rdi, %rcx                # Copy n to rcx
    shr $2, %rcx                  # rcx = n / 4
    
.vector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1    # Square each element
    vaddpd %ymm1, %ymm0, %ymm0    # Add to accumulator
    add $32, %rsi                 # Advance by 4 doubles (32 bytes)
    dec %rcx
    jnz .vector_loop
    
    and $3, %rdi                  # rdi = n % 4
    
.scalar_only:
    test %rdi, %rdi
    jz .finish
    
.scalar_loop:
    movsd (%rsi), %xmm1           # Load one double
    mulsd %xmm1, %xmm1            # Square it
    addsd %xmm1, %xmm0            # Add to sum
    add $8, %rsi
    dec %rdi
    jnz .scalar_loop
    
.finish:
    # Sum all 4 lanes of ymm0 into a single scalar
    vextractf128 $1, %ymm0, %xmm1 # Extract upper 128 bits
    addpd %xmm1, %xmm0            # Add upper and lower halves
    
    # Horizontally add the 2 remaining doubles
    haddpd %xmm0, %xmm0           # xmm0[0] = sum of all elements
    
    # Compute square root
    sqrtsd %xmm0, %xmm0
    
    ret
