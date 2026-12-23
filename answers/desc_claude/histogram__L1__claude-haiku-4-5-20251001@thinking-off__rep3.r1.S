.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram)
    
    # First, initialize hist to all zeros
    xorq %rax, %rax         # rax = 0
    xorq %r8, %r8           # r8 = loop counter for initialization
    
    # Initialize hist array to zeros
    cmpq $0, %rdx
    jle .histogram_loop_start
    
.init_loop:
    cmpq %rdx, %r8
    jge .histogram_loop_start
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp .init_loop
    
.histogram_loop_start:
    # Now process each element in data
    xorq %r8, %r8           # r8 = loop counter for data processing
    
    cmpq $0, %rdi
    jle .histogram_done
    
.histogram_loop:
    cmpq %rdi, %r8
    jge .histogram_done
    
    # Load data[i]
    movq (%rsi,%r8,8), %r9  # r9 = data[i]
    
    # Increment hist[data[i]]
    movq (%rcx,%r9,8), %r10 # r10 = hist[data[i]]
    incq %r10
    movq %r10, (%rcx,%r9,8) # hist[data[i]] = r10
    
    incq %r8
    jmp .histogram_loop
    
.histogram_done:
    ret
