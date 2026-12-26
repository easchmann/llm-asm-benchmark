.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to output histogram)
    
    # First, initialize hist to all zeros
    xor rax, rax            # rax = 0
    xor r8, r8              # r8 = loop counter for initialization
    
    # Initialize hist array to zeros
    cmp rdx, 0
    jle .histogram_loop_start
    
.init_loop:
    cmp r8, rdx
    jge .histogram_loop_start
    mov qword ptr [rcx + r8*8], 0
    inc r8
    jmp .init_loop
    
.histogram_loop_start:
    # Now process each element in data
    xor r8, r8              # r8 = loop counter for data processing
    
    cmp rdi, 0
    jle .histogram_done
    
.histogram_loop:
    cmp r8, rdi
    jge .histogram_done
    
    # Load data[i]
    mov r9, [rsi + r8*8]    # r9 = data[i]
    
    # Increment hist[data[i]]
    mov r10, [rcx + r9*8]   # r10 = hist[data[i]]
    inc r10
    mov [rcx + r9*8], r10   # hist[data[i]] = r10
    
    inc r8
    jmp .histogram_loop
    
.histogram_done:
    ret
