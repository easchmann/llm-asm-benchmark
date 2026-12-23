.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    # Handle the case where n is 0
    testq %rdi, %rdi
    jz .Ldone
    
    xorq %rcx, %rcx                # rcx = loop counter (i = 0)
    
.Lloop:
    cmpq %rdi, %rcx                # if i >= n
    jge .Ldone
    
    # Load a[i] into rax
    movq (%rsi, %rcx, 8), %rax     # rax = a[i]
    
    # Use popcnt instruction (available on most modern x86-64)
    # This counts the number of set bits
    popcntq %rax, %rax             # rax = popcount(a[i])
    
    # Store result in counts[i]
    movq %rax, (%rdx, %rcx, 8)     # counts[i] = rax
    
    # Increment loop counter
    incq %rcx
    jmp .Lloop
    
.Ldone:
    ret
