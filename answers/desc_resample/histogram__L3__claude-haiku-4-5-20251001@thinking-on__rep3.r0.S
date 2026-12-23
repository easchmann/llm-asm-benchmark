.globl histogram

histogram:
    # Arguments:
    # %rdi = n (number of data elements)
    # %rsi = data (pointer to array of n longs)
    # %rdx = nbins (number of bins)
    # %rcx = hist (pointer to array of nbins longs)
    
    # Initialize histogram to zeros
    xorq %r8, %r8
    
init_loop:
    cmpq %rdx, %r8
    jge init_done
    movq $0, (%rcx, %r8, 8)
    incq %r8
    jmp init_loop
    
init_done:
    # Count occurrences of each value in data
    xorq %r8, %r8
    
count_loop:
    cmpq %rdi, %r8
    jge count_done
    movq (%rsi, %r8, 8), %rax
    addq $1, (%rcx, %rax, 8)
    incq %r8
    jmp count_loop
    
count_done:
    ret
