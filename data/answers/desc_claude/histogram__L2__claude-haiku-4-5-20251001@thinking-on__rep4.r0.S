.globl histogram

.text
histogram:
    # Arguments:
    # %rdi = n (number of data elements)
    # %rsi = data (pointer to array of longs)
    # %rdx = nbins (number of bins)
    # %rcx = hist (pointer to histogram array)
    
    # Initialize hist array to zeros
    xor %r8, %r8
    
.init_loop:
    cmp %rdx, %r8
    jge .init_done
    movq $0, (%rcx,%r8,8)
    inc %r8
    jmp .init_loop
    
.init_done:
    # Process data array and update histogram
    xor %r8, %r8
    
.process_loop:
    cmp %rdi, %r8
    jge .done
    
    # Load data[%r8]
    movq (%rsi,%r8,8), %r9
    
    # Increment hist[data[%r8]]
    addq $1, (%rcx,%r9,8)
    
    inc %r8
    jmp .process_loop
    
.done:
    ret
