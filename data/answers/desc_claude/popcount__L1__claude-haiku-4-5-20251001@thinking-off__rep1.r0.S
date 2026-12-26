.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    # Handle the case where n is 0
    test rdi, rdi
    jz .Ldone
    
    # We'll use popcnt instruction if available, but write portable code
    # For maximum compatibility, use the bit manipulation approach
    
    xor rcx, rcx                # rcx = loop counter (i = 0)
    
.Lloop:
    cmp rcx, rdi                # if i >= n
    jge .Ldone
    
    # Load a[i] into rax
    mov rax, [rsi + rcx*8]      # rax = a[i]
    
    # Use popcnt instruction (available on most modern x86-64)
    # This counts the number of set bits
    popcnt rax, rax             # rax = popcount(a[i])
    
    # Store result in counts[i]
    mov [rdx + rcx*8], rax      # counts[i] = rax
    
    # Increment loop counter
    inc rcx
    jmp .Lloop
    
.Ldone:
    ret
