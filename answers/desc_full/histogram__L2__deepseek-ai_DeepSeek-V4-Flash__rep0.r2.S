.globl histogram
.text

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Zero out hist array
    xorq %rax, %rax
    testq %rdx, %rdx
    jz .done_zero
    movq %rcx, %r8
    movq %rdx, %r9
    shlq $3, %r9          # nbins * 8 bytes
    xorq %r10, %r10
.zero_loop:
    movq %rax, (%r8,%r10)
    addq $8, %r10
    cmpq %r10, %r9
    ja .zero_loop
    
.done_zero:
    # Check if n == 0
    testq %rdi, %rdi
    jz .done
    
    # Process data elements
    xorq %r8, %r8          # i = 0
    
    # Main loop - process 8 elements at a time
    movq %rdi, %r9
    andq $-8, %r9          # r9 = n rounded down to multiple of 8
    testq %r9, %r9
    jz .scalar_loop
    
    # Vector loop: process 8 elements at a time
.vector_loop:
    cmpq %r9, %r8
    jge .scalar_loop
    
    # Load 8 data values into ymm0
    vmovdqu (%rsi,%r8,8), %ymm0
    
    # Process elements using vextracti128 to get upper 4 elements
    # and use vpextrq on the XMM halves
    vpextrq $0, %xmm0, %rax
    incq (%rcx,%rax,8)
    vpextrq $1, %xmm0, %rax
    incq (%rcx,%rax,8)
    vpextrq $2, %xmm0, %rax
    incq (%rcx,%rax,8)
    vpextrq $3, %xmm0, %rax
    incq (%rcx,%rax,8)
    
    # Upper 4 elements
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax
    incq (%rcx,%rax,8)
    vpextrq $1, %xmm1, %rax
    incq (%rcx,%rax,8)
    vpextrq $2, %xmm1, %rax
    incq (%rcx,%rax,8)
    vpextrq $3, %xmm1, %rax
    incq (%rcx,%rax,8)
    
    addq $8, %r8
    jmp .vector_loop
    
.scalar_loop:
    cmpq %rdi, %r8
    jge .done
    
    movq (%rsi,%r8,8), %rax
    incq (%rcx,%rax,8)
    incq %r8
    jmp .scalar_loop
    
.done:
    ret
    
.size histogram, .-histogram
