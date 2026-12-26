.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to zeros
    # We need to set hist[0..nbins-1] = 0
    
    xorq %rax, %rax            # rax = 0 (the value to write)
    xorq %r8, %r8              # r8 = loop counter for initialization
    
    # Initialize hist array
    cmpq $0, %rdx              # check if nbins > 0
    jle .done_init
    
.init_loop:
    cmpq %rdx, %r8             # check if r8 < nbins
    jge .done_init
    
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    addq $1, %r8               # increment counter
    jmp .init_loop
    
.done_init:
    # Now process the data array and increment histogram bins
    # rdi = n (loop counter)
    # rsi = data pointer
    # rcx = hist pointer
    
    xorq %r9, %r9              # r9 = loop counter for data processing
    
    cmpq $0, %rdi              # check if n > 0
    jle .done
    
.data_loop:
    cmpq %rdi, %r9             # check if r9 < n
    jge .done
    
    # Load data[r9]
    movq (%rsi, %r9, 8), %rax  # rax = data[r9]
    
    # Increment hist[data[r9]]
    addq $1, (%rcx, %rax, 8)
    
    addq $1, %r9               # increment counter
    jmp .data_loop
    
.done:
    ret
