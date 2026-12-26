.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # Save histogram pointer in r9
    movq %rcx, %r9
    
    # Calculate end of hist array: hist + nbins*8
    lea (%rcx, %rdx, 8), %rax
    
    # r8 will be our pointer for zeroing
    movq %rcx, %r8
    
zero_loop:
    cmpq %rax, %r8
    jge zero_done
    
    movq $0, (%r8)
    addq $8, %r8
    jmp zero_loop
    
zero_done:
    # Now iterate through data and increment histogram
    # rdi = n
    # rsi = data
    # r9 = hist
    
    xorq %r8, %r8           # r8 = 0 (counter)
    
count_loop:
    cmpq %rdi, %r8
    jge count_done
    
    movq (%rsi, %r8, 8), %rax # rax = data[r8]
    addq $1, (%r9, %rax, 8)   # hist[rax]++
    
    addq $1, %r8              # r8++
    jmp count_loop
    
count_done:
    ret
