.globl histogram
histogram:
    # Function: histogram(long n, const long *data, long nbins, long *hist)
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array, output)
    
    # Initialize histogram array to all zeros
    xorq %r8, %r8              # r8 = 0 (loop counter)
    xorq %rax, %rax            # rax = 0 (value to write)
    
init_loop:
    cmpq %rdx, %r8             # if counter >= nbins
    jge init_done              #   exit initialization loop
    movq %rax, (%rcx,%r8,8)    # hist[counter] = 0
    incq %r8
    jmp init_loop
    
init_done:
    # Count occurrences of each value in data array
    xorq %r8, %r8              # r8 = 0 (loop counter)
    
count_loop:
    cmpq %rdi, %r8             # if counter >= n
    jge count_done             #   exit counting loop
    
    movq (%rsi,%r8,8), %rax    # rax = data[counter]
    addq $1, (%rcx,%rax,8)     # hist[data[counter]]++
    incq %r8
    jmp count_loop
    
count_done:
    retq
