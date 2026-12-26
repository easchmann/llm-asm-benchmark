.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = counts (pointer to output array)
    
    # We'll use a simple loop approach with POPCNT instruction
    # which is available on modern x86-64 processors
    
    test rdi, rdi           # Check if n <= 0
    jle .end
    
    xor rcx, rcx            # rcx will be our loop counter
    
.loop:
    cmp rcx, rdi            # Check if we've processed all n elements
    jge .end
    
    # Load a[i] from memory
    mov rax, [rsi + rcx*8]  # rax = a[i]
    
    # Count the number of set bits in rax
    popcnt rax, rax         # rax = popcount(rax)
    
    # Store the result in counts[i]
    mov [rdx + rcx*8], rax  # counts[i] = rax
    
    # Increment counter
    inc rcx
    jmp .loop
    
.end:
    ret
