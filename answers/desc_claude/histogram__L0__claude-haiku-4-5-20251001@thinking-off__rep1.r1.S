.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to 0
    xorq %r8, %r8              # r8 = 0 (loop counter for initialization)
    
    # Initialize histogram array to zeros
    cmpq $0, %rdx              # Check if nbins > 0
    jle .done_init
    
.init_loop:
    cmpq %rdx, %r8
    jge .done_init
    movq $0, (%rcx, %r8, 8)   # hist[r8] = 0
    incq %r8
    jmp .init_loop
    
.done_init:
    # Now increment histogram bins based on data values
    xorq %r8, %r8              # r8 = 0 (loop counter for data)
    
    cmpq $0, %rdi              # Check if n > 0
    jle .done
    
.count_loop:
    cmpq %rdi, %r8
    jge .done
    
    # Load data[i]
    movq (%rsi, %r8, 8), %r9    # r9 = data[i]
    
    # Increment hist[data[i]]
    addq $1, (%rcx, %r9, 8)   # hist[data[i]]++
    
    incq %r8
    jmp .count_loop
    
.done:
    ret
