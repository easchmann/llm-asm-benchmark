.globl histogram
histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of histogram bins)
    # rcx = hist pointer
    
    # Initialize hist to 0
    xorq %r8, %r8          # r8 = loop counter (index)
    
init_loop:
    cmpq %rdx, %r8         # compare r8 with nbins
    jge init_done          # if r8 >= nbins, exit init loop
    
    movq $0, (%rcx, %r8, 8)  # hist[r8] = 0
    addq $1, %r8
    jmp init_loop
    
init_done:
    # Process data array and update histogram bins
    xorq %r8, %r8          # r8 = loop counter (reset to 0)
    
process_loop:
    cmpq %rdi, %r8         # compare r8 with n
    jge process_done       # if r8 >= n, we're done
    
    movq (%rsi, %r8, 8), %rax       # rax = data[r8]
    addq $1, (%rcx, %rax, 8)        # hist[data[r8]]++ (increment bin)
    addq $1, %r8
    jmp process_loop
    
process_done:
    ret
