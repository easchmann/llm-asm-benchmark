.globl histogram

histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to data array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to histogram array)
    
    # First, initialize hist to all zeros
    # We need to set nbins elements of hist to 0
    
    xor rax, rax              # rax = 0
    xor r8, r8                # r8 = 0 (counter for initialization)
    
    # Initialize histogram to zeros
    cmp rdx, 0                # check if nbins > 0
    jle .init_done
    
.init_loop:
    mov qword [rcx + r8*8], 0 # hist[r8] = 0
    add r8, 1
    cmp r8, rdx
    jl .init_loop
    
.init_done:
    # Now iterate through data and increment histogram bins
    # r8 will be our loop counter for data
    xor r8, r8                # r8 = 0 (counter for data iteration)
    
    cmp rdi, 0                # check if n > 0
    jle .done
    
.data_loop:
    mov r9, [rsi + r8*8]      # r9 = data[r8]
    add qword [rcx + r9*8], 1 # hist[data[r8]] += 1
    add r8, 1
    cmp r8, rdi
    jl .data_loop
    
.done:
    ret
