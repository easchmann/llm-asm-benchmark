.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)
    
    # Initialize hist array to all zeros
    xor rax, rax           # rax = 0
    xor r8, r8             # r8 = i (loop counter for initialization)
    
init_loop:
    cmp r8, rdx            # i < nbins?
    jge init_done
    mov qword [rcx + r8*8], rax  # hist[i] = 0
    inc r8
    jmp init_loop
    
init_done:
    # Now iterate through data and increment histogram bins
    xor r9, r9             # r9 = i (loop counter for counting)
    
count_loop:
    cmp r9, rdi            # i < n?
    jge count_done
    
    mov r8, [rsi + r9*8]   # r8 = data[i]
    add qword [rcx + r8*8], 1  # hist[data[i]]++
    
    inc r9
    jmp count_loop
    
count_done:
    ret
