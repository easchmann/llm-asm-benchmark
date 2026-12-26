.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of histogram bins)
    # rcx = hist pointer (output)
    
    # Save arguments that will be clobbered by rep stosq
    movq %rcx, %r8       # r8 = hist
    movq %rdi, %r9       # r9 = n
    
    # Zero out histogram using rep stosq
    movq %rcx, %rdi      # rdi = destination (hist)
    xorq %rax, %rax      # rax = 0 (value to store)
    movq %rdx, %rcx      # rcx = count (nbins)
    rep stosq            # Store rax to [rdi], increment rdi, repeat rcx times
    
    # Process data array
    xorq %rax, %rax      # rax = loop counter (0 to n-1)
    
hist_loop:
    cmpq %r9, %rax       # compare counter with n
    jge hist_done        # if counter >= n, exit loop
    
    movq (%rsi,%rax,8), %r10     # r10 = data[counter]
    addq $1, (%r8,%r10,8)        # hist[data[counter]]++
    
    incq %rax            # counter++
    jmp hist_loop
    
hist_done:
    ret
