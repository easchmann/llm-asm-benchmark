.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram)
    
    xorq %rax, %rax           # rax = 0 (loop counter)
    
    # Initialize histogram to zeros
zero_loop:
    cmpq %rdx, %rax           # compare rax with nbins
    jge zero_done             # if rax >= nbins, exit loop
    movq $0, (%rcx, %rax, 8)  # hist[rax] = 0
    incq %rax                 # rax++
    jmp zero_loop
    
zero_done:
    xorq %rax, %rax           # rax = 0 (reset counter)
    
    # Count occurrences in data
count_loop:
    cmpq %rdi, %rax           # compare rax with n
    jge count_done            # if rax >= n, exit loop
    movq (%rsi, %rax, 8), %r8 # r8 = data[rax]
    incq (%rcx, %r8, 8)       # hist[r8]++
    incq %rax                 # rax++
    jmp count_loop
    
count_done:
    ret
