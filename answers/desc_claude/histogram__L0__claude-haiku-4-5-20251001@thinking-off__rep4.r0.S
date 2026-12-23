.globl histogram

.text
histogram:
    # Arguments:
    # rdi = n (number of data elements)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to 0
    # We need to zero out nbins elements (each 8 bytes)
    
    xor rax, rax           # rax = 0 (will use for zeroing)
    xor r8, r8             # r8 = loop counter for initialization
    
    # Zero out the histogram array
    cmp rdx, 0
    jle .data_loop_start
    
.init_loop:
    cmp r8, rdx
    jge .data_loop_start
    mov qword ptr [rcx + r8*8], 0
    inc r8
    jmp .init_loop
    
.data_loop_start:
    # Now iterate through data array and increment histogram bins
    xor r8, r8             # r8 = loop counter for data
    
    cmp rdi, 0
    jle .done
    
.data_loop:
    cmp r8, rdi
    jge .done
    
    # Load data[i]
    mov r9, [rsi + r8*8]   # r9 = data[i]
    
    # Increment hist[data[i]]
    mov r10, [rcx + r9*8]  # r10 = hist[data[i]]
    inc r10                # r10++
    mov [rcx + r9*8], r10  # hist[data[i]] = r10
    
    inc r8
    jmp .data_loop
    
.done:
    ret
