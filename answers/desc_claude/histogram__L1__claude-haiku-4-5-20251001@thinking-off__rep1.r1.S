.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist to all zeros
    # We need to zero out nbins elements in hist
    
    pushq %rbx
    pushq %r12
    
    movq %rdx, %r12            # r12 = nbins
    movq %rcx, %rbx            # rbx = hist pointer
    
    # Zero out the histogram
    # Use xor to clear rax, then write to hist
    xorq %rax, %rax
    xorq %r8, %r8              # r8 = index for zeroing
    
.zero_loop:
    cmpq %r12, %r8
    jge .zero_done
    movq %rax, (%rbx,%r8,8)
    incq %r8
    jmp .zero_loop
    
.zero_done:
    # Now iterate through data and increment histogram
    # rdi = n (loop counter limit)
    # rsi = data pointer
    # rbx = hist pointer
    # r12 = nbins
    
    xorq %r8, %r8              # r8 = index for data
    
.count_loop:
    cmpq %rdi, %r8
    jge .count_done
    
    # Load data[i]
    movq (%rsi,%r8,8), %rax
    
    # Increment hist[data[i]]
    # rax now contains the bin index
    addq $1, (%rbx,%rax,8)
    
    incq %r8
    jmp .count_loop
    
.count_done:
    popq %r12
    popq %rbx
    ret
