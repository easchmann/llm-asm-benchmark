.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array, output)
    
    # Initialize histogram array to zeros
    xorq %r8, %r8       # counter for init loop
    xorq %r11, %r11     # zero register
.init_loop:
    cmpq %rdx, %r8      # counter < nbins?
    jge .init_done
    movq %r11, (%rcx, %r8, 8)   # hist[counter] = 0
    incq %r8
    jmp .init_loop
    
.init_done:
    # Process each data element to build histogram
    xorq %r9, %r9       # counter for data loop
.data_loop:
    cmpq %rdi, %r9      # counter < n?
    jge .data_done
    
    # Load data[counter] and increment corresponding histogram bin
    movq (%rsi, %r9, 8), %r10   # r10 = data[counter]
    addq $1, (%rcx, %r10, 8)    # hist[r10]++
    
    incq %r9
    jmp .data_loop
    
.data_done:
    ret
