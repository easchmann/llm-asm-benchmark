.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # Clear the histogram array
    xorq %rax, %rax        # rax = 0
    xorq %r8, %r8          # r8 = counter for clearing
    
histogram_clear_loop:
    cmpq %rdx, %r8         # check if r8 < nbins
    jge histogram_process  # if not, move to next phase
    
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8               # r8++
    jmp histogram_clear_loop
    
histogram_process:
    # Process the data array and increment histogram bins
    xorq %r9, %r9          # r9 = counter for data
    
histogram_loop:
    cmpq %rdi, %r9         # check if r9 < n
    jge histogram_done     # if not, we're done
    
    movq (%rsi, %r9, 8), %rax  # rax = data[r9]
    addq $1, (%rcx, %rax, 8)   # hist[rax]++
    
    incq %r9               # r9++
    jmp histogram_loop
    
histogram_done:
    ret
