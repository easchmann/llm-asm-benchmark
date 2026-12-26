.globl histogram
histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # Save arguments since we'll clobber registers
    mov %rdi, %r8      # r8 = n
    mov %rcx, %r9      # r9 = hist pointer
    
    # Zero out histogram using rep stosq
    mov %r9, %rdi      # rdi = hist (destination)
    mov %rdx, %rcx     # rcx = nbins (count)
    xor %rax, %rax     # rax = 0 (value to write)
    rep stosq          # Write rax to memory nbins times
    
    # Build histogram: for each data[i], increment hist[data[i]]
    xor %r10, %r10     # r10 = loop index (0)
    
.L_process_loop:
    cmp %r8, %r10      # if r10 >= n, done
    jge .L_done
    
    # Load data[r10] into r11
    movq (%rsi, %r10, 8), %r11
    
    # Increment hist[data[r10]]
    addq $1, (%r9, %r11, 8)
    
    inc %r10
    jmp .L_process_loop
    
.L_done:
    ret
