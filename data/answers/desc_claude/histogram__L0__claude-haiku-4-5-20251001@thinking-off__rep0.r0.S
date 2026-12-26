.globl histogram

histogram:
    # Arguments (System V calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram)
    
    # First, initialize hist to all zeros
    xor rax, rax            # rax = 0 (for clearing)
    xor r8, r8              # r8 = loop counter for initialization
    
    # Initialize histogram: hist[b] = 0 for b in [0, nbins)
.init_loop:
    cmp r8, rdx             # compare counter with nbins
    jge .init_done
    mov qword ptr [rcx + r8*8], 0  # hist[r8] = 0
    inc r8
    jmp .init_loop
    
.init_done:
    # Now increment histogram bins based on data
    xor r9, r9              # r9 = loop counter for data iteration
    
.count_loop:
    cmp r9, rdi             # compare counter with n
    jge .count_done
    
    # Get data[i]
    mov r10, [rsi + r9*8]   # r10 = data[i]
    
    # Increment hist[data[i]]
    add qword ptr [rcx + r10*8], 1
    
    inc r9
    jmp .count_loop
    
.count_done:
    ret
