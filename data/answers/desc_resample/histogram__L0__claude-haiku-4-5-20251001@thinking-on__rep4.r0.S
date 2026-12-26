.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # Initialize hist array to 0
    xorq %r8, %r8             # r8 = bin counter
    testq %rdx, %rdx
    jz .init_done
    
    xorq %rax, %rax           # rax = 0
    
.init_loop:
    movq %rax, (%rcx, %r8, 8)
    addq $1, %r8
    cmpq %rdx, %r8
    jl .init_loop
    
.init_done:
    # Process the data
    xorq %r9, %r9             # r9 = data index
    testq %rdi, %rdi
    jz .done
    
.data_loop:
    movq (%rsi, %r9, 8), %rax # rax = data[i]
    addq $1, (%rcx, %rax, 8)  # hist[data[i]]++
    addq $1, %r9
    cmpq %rdi, %r9
    jl .data_loop
    
.done:
    ret
