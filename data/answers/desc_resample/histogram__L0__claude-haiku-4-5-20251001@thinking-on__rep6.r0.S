.text
.globl histogram

histogram:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of histogram bins)
    # rcx = hist pointer (output histogram)
    
    # Phase 1: Clear the histogram array
    xorq %rax, %rax          # rax = 0
    xorq %r8, %r8            # r8 = bin counter (0)
    
.clear_loop:
    cmpq %rdx, %r8           # if r8 >= nbins, done clearing
    jge .data_phase
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8                 # r8++
    jmp .clear_loop
    
.data_phase:
    # Phase 2: Process data array and increment histogram
    xorq %r8, %r8            # r8 = data index (0)
    
.data_loop:
    cmpq %rdi, %r8           # if r8 >= n, done
    jge .done
    
    movq (%rsi, %r8, 8), %r9    # r9 = data[r8]
    addq $1, (%rcx, %r9, 8)     # hist[data[r8]]++
    
    incq %r8                 # r8++
    jmp .data_loop
    
.done:
    ret
