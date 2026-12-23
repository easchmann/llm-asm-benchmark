.section .text
.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, initialize hist array to all zeros
    # We need to zero out nbins elements of 8 bytes each
    
    # Use rax as loop counter for initialization
    xor rax, rax                # rax = 0 (loop counter)
    
    # Initialize hist array
    cmp rdx, 0                  # if nbins <= 0, skip initialization
    jle .init_done
    
.init_loop:
    cmp rax, rdx                # while rax < nbins
    jge .init_done
    mov qword ptr [rcx + rax*8], 0  # hist[rax] = 0
    inc rax
    jmp .init_loop
    
.init_done:
    # Now process the data array
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    xor rax, rax                # rax = loop counter (i = 0)
    
    cmp rdi, 0                  # if n <= 0, we're done
    jle .done
    
.data_loop:
    cmp rax, rdi                # while i < n
    jge .done
    
    # Load data[i]
    mov r8, [rsi + rax*8]       # r8 = data[i]
    
    # Increment hist[data[i]]
    add qword ptr [rcx + r8*8], 1
    
    inc rax
    jmp .data_loop
    
.done:
    ret
