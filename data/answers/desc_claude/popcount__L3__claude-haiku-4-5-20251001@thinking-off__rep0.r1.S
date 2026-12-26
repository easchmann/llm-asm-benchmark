.globl popcount

popcount:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case: n <= 0
    testq %rdi, %rdi
    jle .done
    
    xorq %r8, %r8              # r8 = loop counter
    
.loop:
    # Load element from a[r8]
    movq (%rsi,%r8,8), %rax    # rax = a[r8]
    
    # Count set bits using POPCNT instruction
    popcntq %rax, %rax         # rax = popcount(a[r8])
    
    # Store result in counts[r8]
    movq %rax, (%rdx,%r8,8)    # counts[r8] = rax
    
    # Increment loop counter
    incq %r8
    cmpq %rdi, %r8
    jl .loop
    
.done:
    ret
