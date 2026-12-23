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
    
    # Zero out the hist array using vector operations.
    # We'll zero in chunks of 8 longs (64 bytes) using 256-bit stores,
    # then handle any remainder with scalar stores.
    # But first, let's zero out nbins * 8 bytes.
    # nbins can be odd, so let's handle it carefully.
    
    # Number of full 8-long (64-byte) blocks
    movq    %r14, %rax
    shrq    $3, %rax        # rax = nbins / 8
    
    # If rax > 0, zero out full blocks
    testq   %rax, %rax
    jz      1f
    
    movq    %rax, %rcx
    leaq    (%r15), %rdx    # rdx = hist pointer for zeroing
    pxor    %ymm0, %ymm0
2:
    movaps  %ymm0, (%rdx)
    addq    $32, %rdx
    movaps  %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     2b
1:
    # Handle remaining bins (nbins % 8)
    movq    %r14, %rax
    andq    $7, %rax        # rax = nbins % 8
    testq   %rax, %rax
    jz      3f
    leaq    (%r15, %r14, 8), %rdx  # this is wrong, we want hist + (nbins/8*8)*8 = hist + (nbins - nbins%8)*8
    # Actually, after zeroing (nbins/8)*8 elements, the next element is at hist + (nbins/8)*8*8
    movq    %r14, %rax
    shrq    $3, %rax        # rax = nbins/8
    imulq   $8, %rax        # rax = nbins/8 * 8 = number of elements zeroed so far
    leaq    (%r15, %rax, 8), %rdx  # rdx = hist + (zeroed_elements)*8
    # Zero out rax remaining elements (which is nbins%8)
    movq    %r14, %rcx
    andq    $7, %rcx        # rcx = nbins%8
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
    
    # Use a scalar loop. For each element:
    #   Load data[i] (64-bit) into a register
    #   Use it as index into hist
    #   Increment hist[idx]
    
    testq   %r12, %r12
    jz      5f              # if n == 0, skip (but n >= 1 per spec, still safe)
    
    movq    $0, %rax        # rax = i (loop counter)
6:
    # Load data[i]
    movq    (%r13, %rax, 8), %rcx  # rcx = data[i] = bin index
    
    # Load current hist[rcx], increment, store back
    # Since we can't do atomic easily without more complexity, and the problem
    # doesn't require thread safety, a simple read-modify-write is fine.
    # But note: hist[data[i]]++ is not atomic in general C, but for single-threaded it's fine.
    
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
