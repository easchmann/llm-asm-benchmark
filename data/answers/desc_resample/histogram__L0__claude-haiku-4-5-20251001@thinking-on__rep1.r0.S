.globl histogram
.text
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize histogram to zeros using SSE2
    pxor %xmm0, %xmm0        # xmm0 = all zeros
    xor %r8, %r8             # r8 = 0 (loop counter)
    
init_loop:
    cmp %rdx, %r8            # if r8 >= nbins, done
    jge init_done
    
    # Check if we can store 2 qwords at once
    leaq 1(%r8), %r9         # r9 = r8 + 1
    cmp %rdx, %r9            # if r9 >= nbins
    jge init_single
    
    # Store 2 qwords (16 bytes) of zeros
    movdqu %xmm0, (%rcx,%r8,8)
    add $2, %r8
    jmp init_loop
    
init_single:
    # Store 1 qword of zeros for last element (if nbins is odd)
    movq $0, (%rcx,%r8,8)
    inc %r8
    jmp init_loop
    
init_done:
    # Process data array and update histogram
    xor %r8, %r8             # r8 = 0 (data index counter)
    
data_loop:
    cmp %rdi, %r8            # if r8 >= n, done
    jge data_done
    
    movq (%rsi,%r8,8), %r9   # r9 = data[r8]
    addq $1, (%rcx,%r9,8)    # hist[data[r8]]++
    inc %r8
    jmp data_loop
    
data_done:
    ret
