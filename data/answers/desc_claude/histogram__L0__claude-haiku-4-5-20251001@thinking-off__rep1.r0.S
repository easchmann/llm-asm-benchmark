.globl histogram

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to 0
    # We'll zero out the hist array
    
    xor r8, r8              # r8 = 0 (loop counter for initialization)
    
    # Initialize histogram array to zeros
    cmp rdx, 0              # Check if nbins > 0
    jle .done_init
    
.init_loop:
    cmp r8, rdx
    jge .done_init
    movq $0, (rcx, r8, 8)   # hist[r8] = 0
    inc r8
    jmp .init_loop
    
.done_init:
    # Now increment histogram bins based on data values
    xor r8, r8              # r8 = 0 (loop counter for data)
    
    cmp rdi, 0              # Check if n > 0
    jle .done
    
.count_loop:
    cmp r8, rdi
    jge .done
    
    # Load data[i]
    mov r9, (rsi, r8, 8)    # r9 = data[i]
    
    # Increment hist[data[i]]
    addq $1, (rcx, r9, 8)   # hist[data[i]]++
    
    inc r8
    jmp .count_loop
    
.done:
    ret
