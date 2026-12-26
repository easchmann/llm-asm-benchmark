.globl histogram
histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # Zero out histogram array
    xorq %r8, %r8          # r8 = loop counter
    xorq %rax, %rax        # rax = 0
    
.zero_loop:
    cmpq %rdx, %r8         # compare counter with nbins
    jge .zero_done         # if counter >= nbins, exit loop
    movq %rax, (%rcx, %r8, 8)  # hist[r8] = 0
    incq %r8
    jmp .zero_loop
    
.zero_done:
    # Iterate through data and increment histogram bins
    xorq %r8, %r8          # r8 = loop counter for data
    
.data_loop:
    cmpq %rdi, %r8         # compare counter with n
    jge .done               # if counter >= n, exit loop
    
    movq (%rsi, %r8, 8), %rax  # rax = data[r8]
    incq (%rcx, %rax, 8)   # hist[data[r8]]++
    incq %r8
    jmp .data_loop
    
.done:
    ret
