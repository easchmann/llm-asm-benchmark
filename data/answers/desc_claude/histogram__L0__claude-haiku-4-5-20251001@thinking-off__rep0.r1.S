.globl histogram

histogram:
    # Arguments (System V calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram)
    
    # First, initialize hist to all zeros
    xorq %rax, %rax            # rax = 0 (for clearing)
    xorq %r8, %r8              # r8 = loop counter for initialization
    
    # Initialize histogram: hist[b] = 0 for b in [0, nbins)
.init_loop:
    cmpq %rdx, %r8             # compare counter with nbins
    jge .init_done
    movq $0, (%rcx, %r8, 8)    # hist[r8] = 0
    incq %r8
    jmp .init_loop
    
.init_done:
    # Now increment histogram bins based on data
    xorq %r9, %r9              # r9 = loop counter for data iteration
    
.count_loop:
    cmpq %rdi, %r9             # compare counter with n
    jge .count_done
    
    # Get data[i]
    movq (%rsi, %r9, 8), %r10  # r10 = data[i]
    
    # Increment hist[data[i]]
    addq $1, (%rcx, %r10, 8)   # hist[data[i]]++
    
    incq %r9
    jmp .count_loop
    
.count_done:
    ret
