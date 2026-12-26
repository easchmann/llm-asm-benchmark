.globl histogram
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data array)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # Initialize histogram array to all zeros
    xor %r8, %r8        # r8 = loop counter
    
init_loop:
    cmp %r8, %rdx       # compare counter with nbins
    jle init_done       # exit when counter >= nbins
    movq $0, (%rcx, %r8, 8)  # hist[r8] = 0
    inc %r8
    jmp init_loop
    
init_done:
    # Count frequencies from data array
    xor %r8, %r8        # r8 = loop counter
    
count_loop:
    cmp %r8, %rdi       # compare counter with n
    jle done            # exit when counter >= n
    
    mov (%rsi, %r8, 8), %r9      # r9 = data[r8]
    addq $1, (%rcx, %r9, 8)      # hist[data[r8]]++
    
    inc %r8
    jmp count_loop
    
done:
    ret
