.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # Initialize histogram to 0 using AVX
    vpxor %ymm0, %ymm0, %ymm0
    xorq %r8, %r8
    
.init_loop:
    # Check if we can write 4 more longs (32 bytes)
    leaq 4(%r8), %r9
    cmpq %rdx, %r9
    jg .init_remainder
    
    # Write 32 bytes of zeros using 256-bit unaligned move
    vmovdqu %ymm0, (%rcx,%r8,8)
    addq $4, %r8
    jmp .init_loop
    
.init_remainder:
    # Write remaining longs individually
    cmpq %rdx, %r8
    jge .count_phase
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp .init_remainder
    
.count_phase:
    # Count occurrences in data
    xorq %r8, %r8
    
.count_loop:
    cmpq %rdi, %r8
    jge .exit
    
    # Load data element and increment corresponding histogram bin
    movq (%rsi,%r8,8), %r9
    addq $1, (%rcx,%r9,8)
    
    incq %r8
    jmp .count_loop
    
.exit:
    ret
