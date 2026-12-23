.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, clear the histogram array
    # hist[0..nbins-1] = 0
    
    xor rax, rax            # rax = 0 (value to clear with)
    xor r8, r8              # r8 = loop counter for clearing
    
    # Clear histogram: loop through nbins elements
    cmp rdx, 0
    jle .clear_done
    
.clear_loop:
    cmp r8, rdx
    jge .clear_done
    mov qword ptr [rcx + r8*8], 0
    inc r8
    jmp .clear_loop
    
.clear_done:
    # Now process the data array and increment histogram bins
    # Loop through n elements of data
    
    xor r9, r9              # r9 = loop counter for data processing
    
    cmp rdi, 0
    jle .process_done
    
.process_loop:
    cmp r9, rdi
    jge .process_done
    
    # Load data[i]
    mov r10, qword ptr [rsi + r9*8]  # r10 = data[i]
    
    # Increment hist[data[i]]
    mov r11, qword ptr [rcx + r10*8]  # r11 = hist[data[i]]
    inc r11                            # r11++
    mov qword ptr [rcx + r10*8], r11   # hist[data[i]] = r11
    
    inc r9
    jmp .process_loop
    
.process_done:
    ret
