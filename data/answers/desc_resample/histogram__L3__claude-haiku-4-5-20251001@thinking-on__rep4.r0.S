.text
.globl histogram

histogram:
    # Arguments:
    # %rdi = n (number of elements in data)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (number of bins)
    # %rcx = hist (pointer to histogram array)
    
    # Initialize hist array to zero
    xorq %r8, %r8        # counter = 0
    xorq %rax, %rax      # value = 0 (for hist initialization)
    
.zero_loop:
    cmpq %rdx, %r8       # if counter >= nbins, done zeroing
    jge .data_loop_start
    
    movq %rax, (%rcx,%r8,8)  # hist[counter] = 0
    incq %r8
    jmp .zero_loop
    
.data_loop_start:
    # Process data array and build histogram
    xorq %r8, %r8        # reset counter = 0
    
.data_loop:
    cmpq %rdi, %r8       # if counter >= n, done
    jge .exit
    
    # Load data[counter] as index
    movq (%rsi,%r8,8), %r9  # r9 = data[counter]
    
    # Increment hist[r9]
    addq $1, (%rcx,%r9,8)
    
    incq %r8
    jmp .data_loop
    
.exit:
    ret
