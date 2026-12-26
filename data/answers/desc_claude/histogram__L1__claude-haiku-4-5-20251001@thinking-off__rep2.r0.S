.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    # We need to zero nbins elements (each 8 bytes)
    
    xor rax, rax           # rax will hold 0
    xor r8, r8             # r8 = loop counter for zeroing
    
    # Zero out the histogram array
.zero_loop:
    cmp r8, rdx            # compare counter with nbins
    jge .zero_done
    mov qword ptr [rcx + r8*8], 0  # hist[r8] = 0
    inc r8
    jmp .zero_loop
    
.zero_done:
    # Now process the data array and increment histogram
    xor r9, r9             # r9 = loop counter for data
    
.histogram_loop:
    cmp r9, rdi            # compare counter with n
    jge .histogram_done
    
    # Load data[r9]
    mov r10, [rsi + r9*8]  # r10 = data[r9]
    
    # Increment hist[data[r9]]
    mov r11, [rcx + r10*8] # r11 = hist[r10]
    inc r11                # r11++
    mov [rcx + r10*8], r11 # hist[r10] = r11
    
    inc r9
    jmp .histogram_loop
    
.histogram_done:
    ret
