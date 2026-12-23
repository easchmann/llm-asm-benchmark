.globl histogram
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram)
    
    # Initialize histogram to zeros
    xorq %rax, %rax         # rax = 0
    xorq %r8, %r8           # r8 = 0 (loop counter)
    
init_loop:
    cmpq %rdx, %r8          # if counter >= nbins
    jge init_done           # exit initialization
    movq %rax, (%rcx, %r8, 8)  # hist[counter] = 0
    incq %r8
    jmp init_loop
    
init_done:
    # Count occurrences in data
    xorq %r9, %r9           # r9 = 0 (loop counter)
    
count_loop:
    cmpq %rdi, %r9          # if counter >= n
    jge done                # exit counting
    
    movq (%rsi, %r9, 8), %r10  # r10 = data[counter]
    addq $1, (%rcx, %r10, 8)   # hist[data[counter]]++
    incq %r9
    jmp count_loop
    
done:
    ret
