.globl histogram

histogram:
    # Arguments (System V calling convention, x86-64 Linux):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to array of longs)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    xorq %rax, %rax        # rax = 0
    movq %rdx, %r8         # r8 = nbins
    xorq %r9, %r9          # r9 = loop counter for initialization
    
    # Initialize hist array to zeros
    cmpq $0, %r8
    jle .init_done
    
.init_loop:
    cmpq %r8, %r9
    jge .init_done
    movq $0, (%rcx, %r9, 8)
    incq %r9
    jmp .init_loop
    
.init_done:
    # Now iterate through data array and increment histogram counts
    xorq %r10, %r10        # r10 = loop counter for data
    cmpq $0, %rdi
    jle .count_done
    
.count_loop:
    cmpq %rdi, %r10
    jge .count_done
    
    # Get current data value
    movq (%rsi, %r10, 8), %rax
    
    # Increment hist[rax]
    addq $1, (%rcx, %rax, 8)
    
    incq %r10
    jmp .count_loop
    
.count_done:
    ret
