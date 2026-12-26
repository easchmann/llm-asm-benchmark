.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # Initialize histogram to zeros
    xorq %rax, %rax     # rax = 0
    xorq %r8, %r8       # r8 = bin counter
    
.init_loop:
    cmpq %rdx, %r8      # compare counter with nbins
    jge .init_done
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8
    jmp .init_loop
    
.init_done:
    # Iterate through data and count occurrences
    xorq %r8, %r8       # r8 = data counter
    
.count_loop:
    cmpq %rdi, %r8      # compare counter with n
    jge .count_done
    
    movq (%rsi, %r8, 8), %r9  # r9 = data[r8]
    addq $1, (%rcx, %r9, 8)   # hist[data[r8]]++
    incq %r8
    jmp .count_loop
    
.count_done:
    ret
