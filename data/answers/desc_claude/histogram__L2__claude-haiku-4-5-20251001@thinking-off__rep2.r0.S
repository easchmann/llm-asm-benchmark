.globl histogram
.p2align 4
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, initialize hist to all zeros
    # We need to zero out nbins * 8 bytes
    xor rax, rax
    mov r8, rdx              # r8 = nbins
    mov r9, rcx              # r9 = hist pointer
    
    # Zero out the histogram array
    xor r10, r10             # r10 = loop counter for initialization
.L_init_loop:
    cmp r10, r8
    jge .L_init_done
    mov qword ptr [r9 + r10*8], 0
    inc r10
    jmp .L_init_loop
    
.L_init_done:
    # Now iterate through data and increment histogram bins
    xor r10, r10             # r10 = loop counter for data iteration
    
.L_data_loop:
    cmp r10, rdi             # compare counter with n
    jge .L_done
    
    # Load data[i]
    mov r11, [rsi + r10*8]   # r11 = data[i]
    
    # Increment hist[data[i]]
    add qword ptr [r9 + r11*8], 1
    
    inc r10
    jmp .L_data_loop
    
.L_done:
    ret
