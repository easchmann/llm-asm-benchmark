    .text
    .globl axpy
    .type axpy, @function
axpy:
    # n in %rdi, a in %xmm0, x in %rsi, y in %rdx
    
    # Save n in r8 for later use
    mov %rdi, %r8
    
    # Check if n >= 4 for vectorization
    cmp $4, %rdi
    jl .scalar_loop
    
    # Process 4 doubles at a time using SSE2 (2 at a time) 
    # or use AVX for 4 at a time. Let's use AVX for 4 doubles.
    
    # Number of 4-element vectors
    mov %r8, %rax
    shr $2, %rax        # n/4 vectors
    mov %rax, %r9       # save vector count
    
    # Handle 4-element vectors with AVX if available, else SSE2
    # Let's use SSE2 with 2 doubles per iteration for simplicity and correctness
    # Process pairs (2 doubles each)
    
    # Number of pairs
    mov %r8, %r9
    shr $1, %r9         # n/2 pairs
    
    test %r9, %r9
    je .scalar_loop
    
    # SSE2 loop over pairs
    xor %rcx, %rcx      # index counter
.pair_loop:
    movupd (%rsi,%rcx,8), %xmm1   # load x[i], x[i+1]
    movupd (%rdx,%rcx,8), %xmm2   # load y[i], y[i+1]
    
    mulpd %xmm0, %xmm1   # a * x[i], a * x[i+1]
    addpd %xmm2, %xmm1   # a*x[i] + y[i], a*x[i+1] + y[i+1]
    movupd %xmm1, (%rdx,%rcx,8)   # store back
    
    add $2, %rcx        # advance by 2 elements
    dec %r9
    jne .pair_loop
    
    # Handle remaining elements (0 or 1 if n is odd)
    mov %r8, %rax
    and $1, %rax        # remainder (0 or 1)
    test %rax, %rax
    je .done
    
    # Process last element
    shl $3, %rcx        # index * 8 to get byte offset
    movsd (%rsi,%rcx), %xmm1
    movsd (%rdx,%rcx), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rcx)
    jmp .done
    
.scalar_loop:
    # Scalar processing when n < 4
    xor %rcx, %rcx      # index
.scalar_loop_inner:
    test %rcx, %rcx
    cmp %r8, %rcx
    je .done
    
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    
    inc %rcx
    jmp .scalar_loop_inner
    
.done:
    ret
    .size axpy, .-axpy
