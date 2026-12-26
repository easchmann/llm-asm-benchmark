.section .text
.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, initialize hist array to all zeros
    xorq %rax, %rax                # rax = 0 (loop counter)
    
    cmpq $0, %rdx                  # if nbins <= 0, skip initialization
    jle .init_done
    
.init_loop:
    cmpq %rdx, %rax                # while rax < nbins
    jge .init_done
    movq $0, (%rcx, %rax, 8)       # hist[rax] = 0
    incq %rax
    jmp .init_loop
    
.init_done:
    # Now process the data array
    xorq %rax, %rax                # rax = loop counter (i = 0)
    
    cmpq $0, %rdi                  # if n <= 0, we're done
    jle .done
    
.data_loop:
    cmpq %rdi, %rax                # while i < n
    jge .done
    
    # Load data[i]
    movq (%rsi, %rax, 8), %r8      # r8 = data[i]
    
    # Increment hist[data[i]]
    addq $1, (%rcx, %r8, 8)
    
    incq %rax
    jmp .data_loop
    
.done:
    ret
