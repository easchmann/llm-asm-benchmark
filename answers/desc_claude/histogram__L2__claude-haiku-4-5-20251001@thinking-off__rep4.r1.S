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
    cmpq %r8, %rdx         # if nbins <= r8, skip initialization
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
    
    xorq %r8, %r8          # r8 = loop counter for data elements
    
    cmpq %r8, %rdi         # if n <= r8, we're done
    jle .count_done
    
.count_loop:
    # Get data[r8]
    movq (%rsi, %r8, 8), %r9   # r9 = data[r8]
    
    # Increment hist[data[r8]]
    addq $1, (%rcx, %r9, 8)   # hist[r9]++
    
    addq $1, %r8
    cmpq %r8, %rdi
    jl .count_loop
    
.count_done:
    ret
