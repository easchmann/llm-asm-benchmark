.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist to all zeros
    # We need to zero out nbins elements in hist
    
    push rbx
    push r12
    
    mov r12, rdx            # r12 = nbins
    mov rbx, rcx            # rbx = hist pointer
    
    # Zero out the histogram
    # Use xor to clear rax, then write to hist
    xor rax, rax
    xor r8, r8              # r8 = index for zeroing
    
.zero_loop:
    cmp r8, r12
    jge .zero_done
    mov qword ptr [rbx + r8*8], rax
    inc r8
    jmp .zero_loop
    
.zero_done:
    # Now iterate through data and increment histogram
    # rdi = n (loop counter limit)
    # rsi = data pointer
    # rbx = hist pointer
    # r12 = nbins
    
    xor r8, r8              # r8 = index for data
    
.count_loop:
    cmp r8, rdi
    jge .count_done
    
    # Load data[i]
    mov rax, qword ptr [rsi + r8*8]
    
    # Increment hist[data[i]]
    # rax now contains the bin index
    add qword ptr [rbx + rax*8], 1
    
    inc r8
    jmp .count_loop
    
.count_done:
    pop r12
    pop rbx
    ret
