.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, clear the histogram array
    # We need to set all nbins elements to 0
    
    xorq %rax, %rax         # rax = 0
    xorq %r8, %r8           # r8 = loop counter for clearing
    
    # Clear histogram: hist[i] = 0 for all i in [0, nbins)
    cmpq $0, %rdx
    jle .hist_clear_done
    
.hist_clear_loop:
    movq $0, (%rcx, %r8, 8)
    addq $1, %r8
    cmpq %r8, %rdx
    jg .hist_clear_loop
    
.hist_clear_done:
    # Now process the data array
    # For each element data[i], increment hist[data[i]]
    
    xorq %r8, %r8           # r8 = loop counter for data
    cmpq $0, %rdi
    jle .hist_process_done
    
.hist_process_loop:
    # Load data[i]
    movq (%rsi, %r8, 8), %r9    # r9 = data[i]
    
    # Increment hist[data[i]]
    # hist[r9] += 1
    addq $1, (%rcx, %r9, 8)
    
    addq $1, %r8
    cmpq %r8, %rdi
    jg .hist_process_loop
    
.hist_process_done:
    ret
