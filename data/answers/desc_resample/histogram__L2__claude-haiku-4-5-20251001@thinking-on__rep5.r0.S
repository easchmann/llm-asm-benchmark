.globl histogram
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram)
    
    # Initialize hist array to zeros
    xorl %eax, %eax        # eax = 0
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.L_init_loop:
    cmpq %rdx, %r8         # if r8 >= nbins
    jge .L_init_done
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8
    jmp .L_init_loop
    
.L_init_done:
    # Iterate through data and increment corresponding bins
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.L_count_loop:
    cmpq %rdi, %r8         # if r8 >= n
    jge .L_count_done
    movq (%rsi, %r8, 8), %rax  # rax = data[r8]
    incq (%rcx, %rax, 8)   # hist[data[r8]]++
    incq %r8
    jmp .L_count_loop
    
.L_count_done:
    ret
