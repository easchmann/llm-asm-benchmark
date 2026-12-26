    .text
    .globl histogram
    .type histogram, @function
histogram:
    # System V calling convention:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # r12 = n
    # r13 = data
    # r14 = nbins
    # r15 = hist
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist
    
    # Zero out the hist array.
    # nbins elements, each 8 bytes.
    # We'll handle in chunks.
    
    # Number of full 8-element (64-byte) blocks
    movq    %r14, %rax
    shrq    $3, %rax        # rax = nbins / 8
    
    # If rax > 0, zero out full blocks
    testq   %rax, %rax
    jz      1f
    
    movq    %rax, %rcx      # rcx = number of 64-byte blocks
    leaq    (%r15), %rdx    # rdx = hist pointer for zeroing
    pxor    %xmm0, %xmm0
    movdqa  %xmm0, (%rdx)
    movdqa  %xmm0, 16(%rdx)
    movdqa  %xmm0, 32(%rdx)
    movdqa  %xmm0, 48(%rdx)
    addq    $64, %rdx
    decq    %rcx
    jnz     2b
2:
    movdqa  %xmm0, (%rdx)
    movdqa  %xmm0, 16(%rdx)
    movdqa  %xmm0, 32(%rdx)
    movdqa  %xmm0, 48(%rdx)
    addq    $64, %rdx
    decq    %rcx
    jnz     2b
    pxor    %xmm0, %xmm0    # reset for safety
1:
    # Handle remaining bins (nbins % 8)
    movq    %r14, %rax
    andq    $7, %rax        # rax = nbins % 8
    testq   %rax, %rax
    jz      3f
    # Calculate offset: (nbins/8)*8 elements have been zeroed
    movq    %r14, %rdx
    shrq    $3, %rdx        # rdx = nbins/8
    imulq   $8, %rdx        # rdx = (nbins/8)*8 = number of elements zeroed
    leaq    (%r15, %rdx, 8), %rdx  # rdx = pointer to next element
    # Zero out rax remaining elements
    movq    %rax, %rcx
4:
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     4b
3:
    # Now process the data
    # Loop: for i = 0; i < n; i++
    #   idx = data[i]
    #   hist[idx]++
    
    testq   %r12, %r12
    jz      5f              # if n == 0, skip
    
    movq    $0, %rax        # rax = i (loop counter)
6:
    # Load data[i]
    movq    (%r13, %rax, 8), %rcx  # rcx = data[i] = bin index
    
    # Load current hist[rcx], increment, store back
    movq    (%r15, %rcx, 8), %rdx  # rdx = hist[bin]
    incq    %rdx
    movq    %rdx, (%r15, %rcx, 8)
    
    incq    %rax
    cmpq    %r12, %rax
    jne     6b
    
5:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack, "", @progbits
