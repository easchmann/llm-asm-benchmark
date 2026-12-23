.globl histogram

histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize r8 (loop counter) and rax (zero)
    xor %r8, %r8
    xor %rax, %rax
    
    # Clear histogram: set all nbins elements to 0
.L_clear_loop:
    cmp %rdx, %r8
    jge .L_clear_done
    movq %rax, (%rcx,%r8,8)
    addq $1, %r8
    jmp .L_clear_loop
    
.L_clear_done:
    # Initialize r8 for data iteration
    xor %r8, %r8
    
    # Increment histogram entries for each data element
.L_hist_loop:
    cmp %rdi, %r8
    jge .L_hist_done
    
    # Load data[i] into r9
    movq (%rsi,%r8,8), %r9
    
    # Increment hist[data[i]]
    addq $1, (%rcx,%r9,8)
    
    addq $1, %r8
    jmp .L_hist_loop
    
.L_hist_done:
    ret
