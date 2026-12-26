.globl histogram

histogram:
    # Arguments (System V calling convention, x86-64 Linux):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to array of longs)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    # We need to clear nbins * 8 bytes
    
    xor rax, rax           # rax = 0
    mov r8, rdx            # r8 = nbins
    xor r9, r9             # r9 = loop counter for initialization
    
    # Initialize hist array to zeros
    cmp r8, 0
    jle .init_done
    
.init_loop:
    cmp r9, r8
    jge .init_done
    mov qword [rcx + r9*8], 0
    inc r9
    jmp .init_loop
    
.init_done:
    # Now iterate through data array and increment histogram counts
    xor r10, r10           # r10 = loop counter for data
    cmp rdi, 0
    jle .count_done
    
.count_loop:
    cmp r10, rdi
    jge .count_done
    
    # Get current data value
    mov rax, [rsi + r10*8]
    
    # Increment hist[rax]
    add qword [rcx + rax*8], 1
    
    inc r10
    jmp .count_loop
    
.count_done:
    ret
