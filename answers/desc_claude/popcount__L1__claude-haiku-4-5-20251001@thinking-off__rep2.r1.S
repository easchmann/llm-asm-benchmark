.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = counts (pointer to output array)
    
    # We'll use a simple loop approach with POPCNT instruction
    # which is available on modern x86-64 processors
    
    testq %rdi, %rdi        # Check if n <= 0
    jle .end
    
    xorq %rcx, %rcx         # rcx will be our loop counter
    
.loop:
    cmpq %rdi, %rcx         # Check if we've processed all n elements
    jge .end
    
    # Load a[i] from memory
    movq (%rsi, %rcx, 8), %rax  # rax = a[i]
    
    # Count the number of set bits in rax
    popcntq %rax, %rax      # rax = popcount(rax)
    
    # Store the result in counts[i]
    movq %rax, (%rdx, %rcx, 8)  # counts[i] = rax
    
    # Increment counter
    incq %rcx
    jmp .loop
    
.end:
    ret
