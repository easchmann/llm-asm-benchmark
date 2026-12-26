.globl histogram

histogram:
    # rdi = n (length of data)
    # rsi = data pointer
    # rdx = nbins (length of hist)
    # rcx = hist pointer
    
    # Initialize histogram to zeros
    xorq %rax, %rax       # rax = 0
    xorq %r8, %r8         # r8 = counter
    
init_loop:
    cmpq %rdx, %r8        # if counter >= nbins, done
    jge init_done
    movq %rax, (%rcx, %r8, 8)
    incq %r8
    jmp init_loop
    
init_done:
    # Now count occurrences
    xorq %r8, %r8         # r8 = index into data
    
count_loop:
    cmpq %rdi, %r8        # if counter >= n, done
    jge count_done
    
    movq (%rsi, %r8, 8), %rax  # rax = data[counter]
    incq (%rcx, %rax, 8)       # hist[data[counter]]++
    
    incq %r8
    jmp count_loop
    
count_done:
    ret
