.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    # We need to set nbins elements of hist to 0
    
    xorq %rax, %rax           # rax = 0
    xorq %r8, %r8             # r8 = 0 (counter for initialization)
    
    # Initialize histogram to zeros
    cmpq $0, %rdx             # check if nbins > 0
    jle .init_done
    
.init_loop:
    movq $0, (%rcx, %r8, 8)   # hist[r8] = 0
    addq $1, %r8
    cmpq %r8, %rdx
    jg .init_loop
    
.init_done:
    # Now iterate through data and increment histogram bins
    # r8 will be our loop counter for data
    xorq %r8, %r8             # r8 = 0 (counter for data iteration)
    
    cmpq $0, %rdi             # check if n > 0
    jle .done
    
.data_loop:
    movq (%rsi, %r8, 8), %r9  # r9 = data[r8]
    addq $1, (%rcx, %r9, 8)   # hist[data[r8]] += 1
    addq $1, %r8
    cmpq %r8, %rdi
    jg .data_loop
    
.done:
    ret
