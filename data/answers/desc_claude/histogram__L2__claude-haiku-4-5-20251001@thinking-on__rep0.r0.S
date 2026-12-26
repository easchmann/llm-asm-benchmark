.globl histogram

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Zero out the histogram array
    xor %r8, %r8            # r8 = 0 (loop counter)
    
zero_loop:
    cmp %rdx, %r8           # if counter >= nbins
    jge zero_done           # exit zeroing loop
    movq $0, (%rcx, %r8, 8) # hist[counter] = 0
    inc %r8
    jmp zero_loop
    
zero_done:
    # Count occurrences in data array
    xor %r8, %r8            # r8 = 0 (loop counter)
    
count_loop:
    cmp %rdi, %r8           # if counter >= n
    jge count_done          # exit counting loop
    movq (%rsi, %r8, 8), %r9    # r9 = data[counter]
    addq $1, (%rcx, %r9, 8)     # hist[data[counter]]++
    inc %r8
    jmp count_loop
    
count_done:
    ret
