.globl histogram
histogram:
    # rdi = n
    # rsi = data (pointer to array of n longs)
    # rdx = nbins
    # rcx = hist (pointer to array of nbins longs)
    
    # Initialize hist to 0
    xorq %rax, %rax        # rax = 0
    xorq %r8, %r8          # r8 = index for hist
    
.init_loop:
    cmpq %rdx, %r8         # Compare r8 with nbins
    jge .init_done         # Jump if r8 >= nbins
    movq %rax, (%rcx,%r8,8)  # hist[r8] = 0
    incq %r8
    jmp .init_loop
    
.init_done:
    # Process data array
    xorq %r9, %r9          # r9 = index for data
    
.data_loop:
    cmpq %rdi, %r9         # Compare r9 with n
    jge .done              # Jump if r9 >= n
    
    movq (%rsi,%r9,8), %r10  # r10 = data[r9]
    incq (%rcx,%r10,8)     # hist[data[r9]]++
    
    incq %r9
    jmp .data_loop
    
.done:
    ret
