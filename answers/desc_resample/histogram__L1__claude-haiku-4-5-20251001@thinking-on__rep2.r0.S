.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # Clear hist array: set all nbins elements to 0
    xor %rax, %rax         # rax = 0
    xor %r8, %r8           # r8 = loop counter for clearing
    
.Lclear_loop:
    cmp %rdx, %r8          # compare counter with nbins
    jae .Lclear_done       # jump if counter >= nbins
    movq %rax, (%rcx,%r8,8)  # hist[r8] = 0
    inc %r8
    jmp .Lclear_loop
    
.Lclear_done:
    # Process data array: for each data[i], increment hist[data[i]]
    xor %r9, %r9           # r9 = loop counter for data processing
    
.Ldata_loop:
    cmp %rdi, %r9          # compare counter with n
    jae .Ldata_done        # jump if counter >= n
    
    mov (%rsi,%r9,8), %r10 # r10 = data[r9]
    addq $1, (%rcx,%r10,8) # hist[data[r9]]++
    
    inc %r9
    jmp .Ldata_loop
    
.Ldata_done:
    ret
