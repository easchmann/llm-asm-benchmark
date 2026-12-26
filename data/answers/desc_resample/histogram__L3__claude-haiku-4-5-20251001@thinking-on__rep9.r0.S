.globl histogram
histogram:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (number of elements in data)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (number of bins)
    # %rcx = hist (pointer to histogram array)
    
    # Save arguments in preserved locations
    movq %rdi, %r8     # r8 = n
    movq %rsi, %r9     # r9 = data
    movq %rdx, %r10    # r10 = nbins
    movq %rcx, %r11    # r11 = hist
    
    # Initialize histogram to zeros
    movq %r11, %rdi    # rdi = hist (destination)
    xorq %rax, %rax    # rax = 0 (value to fill)
    movq %r10, %rcx    # rcx = nbins (count)
    rep stosq          # zero out hist[0..nbins-1]
    
    # Process data array and count occurrences
    xorq %rcx, %rcx    # rcx = i (loop counter)
    
loop_data:
    cmpq %r8, %rcx     # if i >= n
    jge done_data
    
    movq (%r9, %rcx, 8), %rax  # rax = data[i]
    incq (%r11, %rax, 8)       # hist[data[i]]++
    
    incq %rcx          # i++
    jmp loop_data
    
done_data:
    ret
