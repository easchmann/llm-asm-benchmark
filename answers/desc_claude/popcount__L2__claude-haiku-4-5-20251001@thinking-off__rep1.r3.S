.globl popcount
.type popcount, @function

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    xorq %rcx, %rcx            # rcx = loop counter (i)
    
.loop:
    cmpq %rcx, %rdi            # compare rcx with n
    jle .done                  # exit if rcx >= n
    
    # Load a[i] into rax
    movq (%rsi,%rcx,8), %rax
    
    # Count the number of set bits using POPCNT
    popcntq %rax, %rax
    
    # Store result in counts[i]
    movq %rax, (%rdx,%rcx,8)
    
    # Increment counter and continue
    incq %rcx
    jmp .loop
    
.done:
    ret
