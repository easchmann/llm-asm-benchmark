.globl histogram

histogram:
    # Arguments (System V x86-64 ABI):
    #   rdi = n (number of elements in data)
    #   rsi = data (pointer to array of longs)
    #   rdx = nbins (number of histogram bins)
    #   rcx = hist (pointer to histogram array)
    
    # Phase 1: Clear histogram array
    xor %r8, %r8        # Initialize counter to 0
    
.L_clear_loop:
    cmp %rdx, %r8       # Compare counter with nbins
    jge .L_clear_done   # If counter >= nbins, exit loop
    movq $0, (%rcx, %r8, 8)  # Set hist[counter] = 0
    addq $1, %r8        # Increment counter
    jmp .L_clear_loop
    
.L_clear_done:
    # Phase 2: Accumulate histogram
    xor %r9, %r9        # Initialize counter to 0
    
.L_count_loop:
    cmp %rdi, %r9       # Compare counter with n
    jge .L_count_done   # If counter >= n, exit loop
    movq (%rsi, %r9, 8), %r10  # Load data[counter] into r10
    addq $1, (%rcx, %r10, 8)   # Increment hist[data[counter]]
    addq $1, %r9        # Increment counter
    jmp .L_count_loop
    
.L_count_done:
    ret
