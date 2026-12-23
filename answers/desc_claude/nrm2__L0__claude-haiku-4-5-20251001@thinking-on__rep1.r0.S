.globl nrm2
nrm2:
    # double nrm2(long n, const double *x)
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # Returns xmm0 = sqrt of sum of squares
    
    xorpd %xmm0, %xmm0          # Initialize accumulator to 0.0
    
    cmp $4, %rdi
    jl .handle_remainder
    
    # Process 4-element chunks using AVX2
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4
    
.loop_avx2:
    # Load 4 doubles
    vmovupd (%rsi), %ymm1
    
    # Compute x[i]^2 for all 4 elements
    vmulpd %ymm1, %ymm1, %ymm1
    
    # Horizontal reduction of 4 squared values
    # Extract upper 128 bits (elements 2 and 3)
    vextractf128 $1, %ymm1, %xmm2
    # Lower 128 bits (elements 0 and 1) remain in xmm1
    
    # Pairwise add: xmm1 = [e0+e2, e1+e3]
    addpd %xmm2, %xmm1
    
    # Horizontal add the two remaining values
    movapd %xmm1, %xmm2
    shufpd $1, %xmm1, %xmm2
    addsd %xmm2, %xmm1          # xmm1[0] = sum of all 4
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Move to next 4 elements
    add $32, %rsi               # 4 * 8 bytes
    dec %rax
    jnz .loop_avx2
    
.handle_remainder:
    # Process remaining 0-3 elements
    and $3, %rdi                # rdi = n % 4
    
.loop_scalar:
    test %rdi, %rdi
    jz .compute_sqrt
    
    # Load one double, square it, and add to accumulator
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    dec %rdi
    jnz .loop_scalar
    
.compute_sqrt:
    sqrtsd %xmm0, %xmm0
    ret
