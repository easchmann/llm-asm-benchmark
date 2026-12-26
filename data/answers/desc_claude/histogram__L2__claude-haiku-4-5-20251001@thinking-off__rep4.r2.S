.globl histogram
.section .text

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    xorq %r8, %r8          # r8 = 0 (loop counter for initialization)
    
    # Clear histogram array
    cmpq %r8, %rdx         # compare r8 with nbins
    jle .init_done
    
.init_loop:
    movq $0, (%rcx, %r8, 8)  # hist[r8] = 0
    addq $1, %r8
    cmpq %r8, %rdx
    jl .init_loop
    
.init_done:
    # Now count occurrences
    # rdi = n (number of elements)
    # rsi = data pointer
    # rdx = nbins
    # rcx = hist pointer
    
    xorq %r9, %r9          # r9 = loop counter for data elements (use r9, not r8)
    
    cmpq %r9, %rdi         # if n <= r9, we're done
    jle .count_done
    
.count_loop:
    # Get data[r9]
    movq (%rsi, %r9, 8), %r8   # r8 = data[r9]
    
    # Increment hist[data[r9]]
    addq $1, (%rcx, %r8, 8)   # hist[r8]++
    
    addq $1, %r9
    cmpq %r9, %rdi
    jl .count_loop
    
.count_done:
    ret
