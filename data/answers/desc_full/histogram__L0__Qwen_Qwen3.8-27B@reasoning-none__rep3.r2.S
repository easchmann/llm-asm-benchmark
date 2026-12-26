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
    jz      .L_skip_blocks
    
    movq    %rax, %rcx      # rcx = number of 64-byte blocks
    leaq    (%r15), %rdx    # rdx = hist pointer for zeroing
    pxor    %xmm0, %xmm0
.L_zero_block:
    movdqa  %xmm0, (%rdx)
    movdqa  %xmm0, 16(%rdx)
    movdqa  %xmm0, 32(%rdx)
    movdqa  %xmm0, 48(%rdx)
    addq    $64, %rdx
    decq    %rcx
    jnz     .L_zero_block
.L_skip_blocks:
    # Handle remaining bins (nbins % 8)
    movq    %r14, %rax
    andq    $7, %rax        # rax = nbins % 8
    testq   %rax, %rax
    jz      .L_done_zero
    
    # Calculate offset: (nbins/8)*8 elements have been zeroed
    movq    %r14, %rdx
    shrq    $3, %rdx        # rdx = nbins/8
    imulq   $8, %rdx        # rdx = (nbins/8)*8 = number of elements zeroed
    leaq    (%r15, %rdx, 8), %rdx  # rdx = pointer to next element
    # Zero out rax remaining elements
    movq    %rax, %rcx
.L_zero_remaining:
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_zero_remaining
.L_done_zero:
    # Now process the data
    # Loop: for i = 0; i < n; i++
    #   idx = data[i]
    #   hist[idx]++
    
    testq   %r12, %r12
    jz      .L_done
    
    movq    $0, %rax        # rax = i (loop counter)
.L_loop:
    # Load data[i]
    movq    (%r13, %rax, 8), %rcx  # rcx = data[i] = bin index
    
    # Load current hist[rcx], increment, store back
    movq    (%r15, %rcx, 8), %rdx  # rdx = hist[bin]
    incq    %rdx
    movq    %rdx, (%r15, %rcx, 8)
    
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_loop
    
.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack, "", @progbits
