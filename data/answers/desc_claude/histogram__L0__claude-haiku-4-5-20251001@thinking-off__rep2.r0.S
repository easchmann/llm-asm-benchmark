.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # First, initialize hist array to zeros
    # We need to set hist[0..nbins-1] = 0
    
    xor rax, rax            # rax = 0 (the value to write)
    xor r8, r8              # r8 = loop counter for initialization
    
    # Initialize hist array
    cmp rdx, 0              # check if nbins > 0
    jle .done_init
    
.init_loop:
    cmp r8, rdx             # check if r8 < nbins
    jge .done_init
    
    mov qword ptr [rcx + r8*8], rax  # hist[r8] = 0
    add r8, 1               # increment counter
    jmp .init_loop
    
.done_init:
    # Now process the data array and increment histogram bins
    # rdi = n (loop counter)
    # rsi = data pointer
    # rcx = hist pointer
    
    xor r9, r9              # r9 = loop counter for data processing
    
    cmp rdi, 0              # check if n > 0
    jle .done
    
.data_loop:
    cmp r9, rdi             # check if r9 < n
    jge .done
    
    # Load data[r9]
    mov rax, [rsi + r9*8]   # rax = data[r9]
    
    # Increment hist[data[r9]]
    add qword ptr [rcx + rax*8], 1
    
    add r9, 1               # increment counter
    jmp .data_loop
    
.done:
    ret
