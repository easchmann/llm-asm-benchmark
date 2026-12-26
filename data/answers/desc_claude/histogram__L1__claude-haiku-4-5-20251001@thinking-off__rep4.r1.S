.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, clear the histogram array
    # hist[0..nbins-1] = 0
    
    xorq %rax, %rax         # rax = 0 (value to clear with)
    xorq %r8, %r8           # r8 = loop counter for clearing
    
    # Clear histogram: loop through nbins elements
    cmpq $0, %rdx
    jle .clear_done
    
.clear_loop:
    cmpq %rdx, %r8
    jge .clear_done
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp .clear_loop
    
.clear_done:
    # Now process the data array and increment histogram bins
    # Loop through n elements of data
    
    xorq %r9, %r9           # r9 = loop counter for data processing
    
    cmpq $0, %rdi
    jle .process_done
    
.process_loop:
    cmpq %rdi, %r9
    jge .process_done
    
    # Load data[i]
    movq (%rsi,%r9,8), %r10  # r10 = data[i]
    
    # Increment hist[data[i]]
    movq (%rcx,%r10,8), %r11  # r11 = hist[data[i]]
    incq %r11                  # r11++
    movq %r11, (%rcx,%r10,8)   # hist[data[i]] = r11
    
    incq %r9
    jmp .process_loop
    
.process_done:
    ret
