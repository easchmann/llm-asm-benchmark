.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    # %rdi = n (number of elements in data)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (number of histogram bins)
    # %rcx = hist (pointer to histogram array)
    
    # Save arguments in caller-saved registers
    # (rep stosq will clobber rdi, rcx, rsi, rdi)
    movq %rdi, %r10     # %r10 = n
    movq %rsi, %r11     # %r11 = data
    movq %rcx, %r9      # %r9 = hist
    
    # Zero the histogram array using rep stosq
    movq %r9, %rdi      # %rdi = hist (destination for stosq)
    movq %rdx, %rcx     # %rcx = nbins (count for stosq)
    xorq %rax, %rax     # %rax = 0 (value to store)
    rep stosq           # store %rax to [%rdi], %rcx times
    
    # Count occurrences in data array
    xorq %r8, %r8       # %r8 = 0 (loop counter)
    
.count_loop:
    cmpq %r10, %r8      # compare counter with n
    jge .count_done     # jump if counter >= n
    
    movq (%r11,%r8,8), %rax  # %rax = data[counter]
    incq (%r9,%rax,8)        # hist[data[counter]]++
    
    incq %r8            # counter++
    jmp .count_loop
    
.count_done:
    ret
