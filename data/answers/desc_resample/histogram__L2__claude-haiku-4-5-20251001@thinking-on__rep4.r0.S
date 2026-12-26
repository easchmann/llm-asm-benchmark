.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to array of n longs)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to array of nbins longs, output)
    
    # Initialize histogram to zeros
    xorq %rax, %rax        # rax = counter (starts at 0)
    
.init_loop:
    cmpq %rdx, %rax        # compare rax with nbins
    jge .init_done         # if rax >= nbins, jump out
    movq $0, (%rcx,%rax,8) # hist[rax] = 0
    incq %rax              # rax++
    jmp .init_loop
    
.init_done:
    # Iterate through data and increment histogram
    xorq %rax, %rax        # rax = counter (starts at 0)
    
.data_loop:
    cmpq %rdi, %rax        # compare rax with n
    jge .done              # if rax >= n, jump out
    movq (%rsi,%rax,8), %r8 # r8 = data[rax]
    incq (%rcx,%r8,8)      # hist[data[rax]]++
    incq %rax              # rax++
    jmp .data_loop
    
.done:
    ret
