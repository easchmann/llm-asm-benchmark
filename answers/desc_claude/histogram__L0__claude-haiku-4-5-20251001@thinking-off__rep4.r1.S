.globl histogram

.text
histogram:
    # Arguments:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to 0
    # We need to zero out nbins elements (each 8 bytes)
    
    xorq %rax, %rax        # rax = 0 (will use for zeroing)
    xorq %r8, %r8          # r8 = loop counter for initialization
    
    # Zero out the histogram array
    cmpq $0, %rdx
    jle .data_loop_start
    
.init_loop:
    cmpq %rdx, %r8
    jge .data_loop_start
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp .init_loop
    
.data_loop_start:
    # Now iterate through data array and increment histogram bins
    xorq %r8, %r8          # r8 = loop counter for data
    
    cmpq $0, %rdi
    jle .done
    
.data_loop:
    cmpq %rdi, %r8
    jge .done
    
    # Load data[i]
    movq (%rsi,%r8,8), %r9    # r9 = data[i]
    
    # Increment hist[data[i]]
    movq (%rcx,%r9,8), %r10   # r10 = hist[data[i]]
    incq %r10                  # r10++
    movq %r10, (%rcx,%r9,8)   # hist[data[i]] = r10
    
    incq %r8
    jmp .data_loop
    
.done:
    ret
