.globl histogram
.p2align 4
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, initialize hist to all zeros
    xorq %rax, %rax          # rax = 0
    movq %rdx, %r8           # r8 = nbins
    movq %rcx, %r9           # r9 = hist pointer
    
    # Zero out the histogram array
    xorq %r10, %r10          # r10 = loop counter for initialization
.L_init_loop:
    cmpq %r8, %r10
    jge .L_init_done
    movq $0, (%r9, %r10, 8)
    incq %r10
    jmp .L_init_loop
    
.L_init_done:
    # Now iterate through data and increment histogram bins
    xorq %r10, %r10          # r10 = loop counter for data iteration
    
.L_data_loop:
    cmpq %rdi, %r10          # compare counter with n
    jge .L_done
    
    # Load data[i]
    movq (%rsi, %r10, 8), %r11   # r11 = data[i]
    
    # Increment hist[data[i]]
    addq $1, (%r9, %r11, 8)
    
    incq %r10
    jmp .L_data_loop
    
.L_done:
    ret
