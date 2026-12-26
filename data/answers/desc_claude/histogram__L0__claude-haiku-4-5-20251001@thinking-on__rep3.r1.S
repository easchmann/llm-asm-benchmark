.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize histogram to all zeros using AVX2
    vpxor %ymm0, %ymm0, %ymm0
    xorq %r8, %r8
    
.clear_loop:
    cmpq %rdx, %r8
    jge .process_start
    
    movq %rdx, %r9
    subq %r8, %r9
    cmpq $4, %r9
    jl .clear_one
    
    # Store 4 longs (32 bytes) of zeros
    vmovdqu %ymm0, (%rcx, %r8, 8)
    addq $4, %r8
    jmp .clear_loop
    
.clear_one:
    # Store 1 long of zeros
    movq $0, (%rcx, %r8, 8)
    incq %r8
    jmp .clear_loop
    
.process_start:
    xorq %r8, %r8
    
.process_loop:
    cmpq %rdi, %r8
    jge .done
    
    # Load data[i]
    movq (%rsi, %r8, 8), %r9
    
    # Increment hist[data[i]]
    addq $1, (%rcx, %r9, 8)
    
    incq %r8
    jmp .process_loop
    
.done:
    vzeroupper
    ret
