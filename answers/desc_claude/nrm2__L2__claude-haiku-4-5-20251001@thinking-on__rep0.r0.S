.globl nrm2
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Returns the Euclidean norm in xmm0 (double)
    
    # Initialize result accumulator
    xorpd %xmm0, %xmm0
    
    # Handle empty vector
    cmp $1, %rdi
    jl .done
    
    # For small vectors, use scalar path
    cmp $4, %rdi
    jl .scalar_only
    
    # Use vectorized path for larger vectors
    vpxor %ymm1, %ymm1, %ymm1  # YMM sum accumulator
    
    # Process 4 doubles at a time
    mov %rdi, %rax
    shr $2, %rax  # rax = n / 4
    
    xor %r8, %r8  # Loop counter (element index)
    
.vector_loop:
    # Load 4 doubles
    vmovupd (%rsi, %r8, 8), %ymm2
    
    # Square each element
    vmulpd %ymm2, %ymm2, %ymm2
    
    # Add to sum accumulator
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Next 4 elements
    add $4, %r8
    dec %rax
    jnz .vector_loop
    
    # Horizontal reduction of ymm1 to scalar in xmm0
    # Extract upper 128 bits
    vextractf128 $1, %ymm1, %xmm2
    # Add upper to lower: xmm1 = [a+c, b+d]
    addpd %xmm2, %xmm1
    # Sum the two elements by shuffling and adding
    movapd %xmm1, %xmm2
    shufpd $1, %xmm2, %xmm2  # xmm2 = [b+d, a+c]
    addsd %xmm2, %xmm1  # xmm1[0] = a+c+b+d
    movsd %xmm1, %xmm0
    
    # Handle remaining elements (n % 4)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .take_sqrt
    
    # Calculate start position for remainder
    mov %rdi, %rcx
    and $~3, %rcx
    
.scalar_remainder:
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    cmp %rcx, %rdi
    jne .scalar_remainder
    
    jmp .take_sqrt
    
.scalar_only:
    # Process all elements in scalar mode
    xor %rcx, %rcx
    
.scalar_loop:
    cmp %rcx, %rdi
    jle .take_sqrt
    
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    jmp .scalar_loop
    
.take_sqrt:
    sqrtsd %xmm0, %xmm0
    
.done:
    ret
