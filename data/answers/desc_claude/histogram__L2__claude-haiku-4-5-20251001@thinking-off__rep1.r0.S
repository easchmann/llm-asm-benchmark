.section .text
.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to array of n longs)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to array of nbins longs)
    
    # First, initialize hist to all zeros
    # We need to zero out nbins long values (8 bytes each)
    
    mov rax, rdx        # rax = nbins
    xor r8, r8          # r8 = 0 (for zeroing)
    
    # Zero out the histogram array
    test rax, rax
    jz .done_init
    
    mov r9, rcx         # r9 = hist pointer
    xor r10, r10        # r10 = counter
    
.zero_loop:
    cmp r10, rax
    jge .done_init
    mov qword [r9 + r10*8], 0
    inc r10
    jmp .zero_loop
    
.done_init:
    # Now process the data array
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    test rdi, rdi
    jz .finish
    
    xor r10, r10        # r10 = loop counter (i)
    
.count_loop:
    cmp r10, rdi
    jge .finish
    
    # Load data[i]
    mov rax, [rsi + r10*8]
    
    # Increment hist[data[i]]
    inc qword [rcx + rax*8]
    
    inc r10
    jmp .count_loop
    
.finish:
    ret
