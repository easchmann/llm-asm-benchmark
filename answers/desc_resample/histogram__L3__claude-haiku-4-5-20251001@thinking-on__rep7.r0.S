.globl histogram
histogram:
    # Arguments:
    # %rdi = n (number of elements in data)
    # %rsi = data pointer
    # %rdx = nbins (number of histogram bins)
    # %rcx = hist pointer (output)
    
    # Initialize histogram array to 0
    xorq %rax, %rax           # Set rax to 0
    xorq %r8, %r8             # Set r8 to 0 (bin counter)
    
init_loop:
    cmpq %rdx, %r8            # Compare counter with nbins
    jge init_done             # If counter >= nbins, exit loop
    movq %rax, (%rcx, %r8, 8) # hist[r8] = 0
    incq %r8                  # Increment counter
    jmp init_loop
    
init_done:
    # Process data array: count occurrences
    xorq %r8, %r8             # Set r8 to 0 (data index)
    
count_loop:
    cmpq %rdi, %r8            # Compare index with n
    jge done                  # If index >= n, exit loop
    movq (%rsi, %r8, 8), %rax # Load data[r8] into rax
    incq (%rcx, %rax, 8)      # Increment hist[data[r8]]
    incq %r8                  # Increment data index
    jmp count_loop
    
done:
    ret
