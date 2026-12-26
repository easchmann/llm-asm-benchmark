.globl histogram
histogram:
    # %rdi = n (number of elements in data)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (number of bins)
    # %rcx = hist (pointer to histogram array)
    
    # Clear hist array to 0
    xorq %r8, %r8              # r8 = 0 (loop counter for init)
    
init_loop:
    cmpq %rdx, %r8             # compare counter with nbins
    jge init_done              # if counter >= nbins, done
    movq $0, (%rcx, %r8, 8)    # hist[r8] = 0
    incq %r8                   # increment counter
    jmp init_loop
    
init_done:
    # Count occurrences in data array
    xorq %r8, %r8              # r8 = 0 (loop counter for counting)
    
count_loop:
    cmpq %rdi, %r8             # compare counter with n
    jge count_done             # if counter >= n, done
    movq (%rsi, %r8, 8), %r9   # r9 = data[counter]
    incq (%rcx, %r9, 8)        # hist[data[counter]]++
    incq %r8                   # increment counter
    jmp count_loop
    
count_done:
    retq
