.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize hist array to 0
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.L_init:
    cmpq %rdx, %r8         # Compare counter with nbins
    jge .L_process         # If r8 >= nbins, start processing
    movq $0, (%rcx,%r8,8)  # hist[r8] = 0
    incq %r8               # r8++
    jmp .L_init
    
.L_process:
    # Count occurrences in data array
    xorq %r8, %r8          # r8 = 0 (loop counter)
    
.L_loop:
    cmpq %rdi, %r8         # Compare counter with n
    jge .L_done            # If r8 >= n, we're done
    
    movq (%rsi,%r8,8), %r9 # r9 = data[r8]
    addq $1, (%rcx,%r9,8)  # hist[r9]++
    
    incq %r8               # r8++
    jmp .L_loop
    
.L_done:
    ret
