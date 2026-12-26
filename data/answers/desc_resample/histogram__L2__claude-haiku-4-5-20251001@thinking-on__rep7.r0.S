.globl histogram
histogram:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # Initialize hist array to zeros
    xor r8, r8
    
.zero_loop:
    cmp r8, rdx
    jge .count_loop
    movq $0, (rcx, r8, 8)
    inc r8
    jmp .zero_loop
    
.count_loop:
    # Iterate through data and count occurrences
    xor r8, r8
    
.loop:
    cmp r8, rdi
    jge .done
    
    # Load data[r8]
    movq (rsi, r8, 8), r9
    
    # Increment hist[data[r8]]
    addq $1, (rcx, r9, 8)
    
    inc r8
    jmp .loop
    
.done:
    ret
