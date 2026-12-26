.text
.globl histogram

histogram:
    # Arguments:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer (output)
    
    # Save n and hist pointer for later use
    movq %rdi, %r8         # r8 = n
    movq %rcx, %r9         # r9 = hist (save before rcx gets clobbered)
    
    # Clear histogram: hist[0..nbins-1] = 0
    # Use rep stosq for efficient memory clearing
    movq %rcx, %rdi        # rdi = hist destination address
    xorq %rax, %rax        # rax = 0 (value to store)
    movq %rdx, %rcx        # rcx = nbins (repeat count)
    rep stosq              # Store rax to [rdi], nbins times
    
    # Iterate through data and update histogram bins
    xorq %r10, %r10        # r10 = 0 (data index counter)
    
.hist_loop:
    # Check if we've processed all data elements
    cmpq %r8, %r10
    jge .done_hist
    
    # Load data[i] into rax
    movq (%rsi, %r10, 8), %rax
    
    # Increment hist[data[i]]
    addq $1, (%r9, %rax, 8)
    
    # Next iteration
    incq %r10
    jmp .hist_loop
    
.done_hist:
    ret
