.globl histogram

.text
histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to zeros
    # We need to zero out nbins elements (each 8 bytes)
    
    push rbx
    push r12
    push r13
    
    mov r12, rcx            # r12 = hist pointer
    mov r13, rdx            # r13 = nbins
    mov rbx, rsi            # rbx = data pointer
    
    # Zero out the histogram array
    # hist[0..nbins-1] = 0
    xor rax, rax            # rax = 0
    xor rcx, rcx            # rcx = loop counter
    
.zero_loop:
    cmp rcx, r13            # if rcx >= nbins, done zeroing
    jge .zero_done
    
    mov qword ptr [r12 + rcx*8], rax  # hist[rcx] = 0
    inc rcx
    jmp .zero_loop
    
.zero_done:
    # Now process the data array
    # for i = 0 to n-1:
    #     value = data[i]
    #     hist[value]++
    
    xor rcx, rcx            # rcx = loop counter (i)
    
.count_loop:
    cmp rcx, rdi            # if rcx >= n, done counting
    jge .count_done
    
    mov rax, [rbx + rcx*8]  # rax = data[i]
    # rax now contains a value between 0 and nbins-1
    
    # Increment hist[rax]
    inc qword ptr [r12 + rax*8]
    
    inc rcx
    jmp .count_loop
    
.count_done:
    pop r13
    pop r12
    pop rbx
    ret
