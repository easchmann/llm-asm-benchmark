.globl histogram
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array, output)
    
    # Clear histogram array to zeros
    xor %r8, %r8            # r8 = 0 (loop index for clearing)
    
.clear_hist:
    cmp %rdx, %r8           # Compare r8 with rdx
    jge .start_counting     # Jump if r8 >= rdx (done clearing)
    
    movq $0, (%rcx, %r8, 8) # hist[r8] = 0
    addq $1, %r8            # r8++
    jmp .clear_hist
    
.start_counting:
    # Process data array and count occurrences
    xor %r8, %r8            # r8 = 0 (loop index for counting)
    
.count_loop:
    cmp %rdi, %r8           # Compare r8 with rdi (n)
    jge .done                # Jump if r8 >= n (done counting)
    
    movq (%rsi, %r8, 8), %r9    # r9 = data[r8]
    addq $1, (%rcx, %r9, 8)     # hist[r9]++
    addq $1, %r8                # r8++
    jmp .count_loop
    
.done:
    ret
