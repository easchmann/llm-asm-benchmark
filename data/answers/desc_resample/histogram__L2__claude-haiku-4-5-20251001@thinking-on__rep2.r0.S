.globl histogram
histogram:
    # %rdi = n (size of data array)
    # %rsi = data (pointer to data array)
    # %rdx = nbins (size of hist array)
    # %rcx = hist (pointer to histogram array)
    
    # Initialize histogram to all zeros
    xor %rax, %rax           # rax = 0
    xor %r8, %r8             # r8 = counter for initialization loop
    
init_hist:
    cmp %r8, %rdx            # compare counter with nbins
    jge init_done
    movq %rax, (%rcx,%r8,8)  # hist[r8] = 0
    inc %r8
    jmp init_hist
    
init_done:
    # Count occurrences of each value
    xor %r8, %r8             # r8 = counter for data loop
    
count_hist:
    cmp %r8, %rdi            # compare counter with n
    jge count_done
    movq (%rsi,%r8,8), %r9   # r9 = data[r8]
    addq $1, (%rcx,%r9,8)    # hist[data[r8]]++
    inc %r8
    jmp count_hist
    
count_done:
    ret
