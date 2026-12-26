.globl histogram

histogram:
    # Arguments:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist
    
    # Initialize hist array to zeros
    xor %r8, %r8        # counter = 0
    
init_loop:
    cmp %rdx, %r8       # compare counter with nbins
    jge init_done       # if counter >= nbins, done
    movq $0, (%rcx, %r8, 8)     # hist[counter] = 0
    inc %r8             # counter++
    jmp init_loop
    
init_done:
    # Iterate through data array and count occurrences
    xor %r8, %r8        # counter = 0
    
count_loop:
    cmp %rdi, %r8       # compare counter with n
    jge count_done      # if counter >= n, done
    
    movq (%rsi, %r8, 8), %r9    # r9 = data[counter]
    addq $1, (%rcx, %r9, 8)     # hist[r9]++
    
    inc %r8             # counter++
    jmp count_loop
    
count_done:
    ret
