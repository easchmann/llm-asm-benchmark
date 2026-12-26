.globl histogram
.section .text

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    xor r8, r8          # r8 = 0 (loop counter for initialization)
    
    # Clear histogram array
    cmp rdx, r8         # if nbins <= 0, skip initialization
    jle .init_done
    
.init_loop:
    movq $0, (rcx, r8, 8)  # hist[r8] = 0
    add $1, r8
    cmp rdx, r8
    jl .init_loop
    
.init_done:
    # Now count occurrences
    # rdi = n (number of elements)
    # rsi = data pointer
    # rdx = nbins
    # rcx = hist pointer
    
    xor r8, r8          # r8 = loop counter for data elements
    
    cmp rdi, r8         # if n <= 0, we're done
    jle .count_done
    
.count_loop:
    # Get data[r8]
    movq (rsi, r8, 8), r9   # r9 = data[r8]
    
    # Increment hist[data[r8]]
    addq $1, (rcx, r9, 8)   # hist[r9]++
    
    add $1, r8
    cmp rdi, r8
    jl .count_loop
    
.count_done:
    ret
