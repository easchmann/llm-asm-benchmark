.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    testq %rdi, %rdi
    jle .done
    
    xorq %rcx, %rcx        # rcx = loop counter
    
.loop:
    cmpq %rcx, %rdi        # compare rdi with rcx
    jle .done              # jump if rdi <= rcx (done looping)
    
    # Load a[i]
    movq (%rsi, %rcx, 8), %rax
    
    # Count set bits in rax using Brian Kernighan's algorithm
    xorq %r8, %r8          # r8 = count
    
.count_loop:
    testq %rax, %rax
    jz .count_done
    
    # v &= v - 1 (clear the lowest set bit)
    movq %rax, %r9
    decq %r9
    andq %r9, %rax
    
    # increment count
    incq %r8
    
    jmp .count_loop
    
.count_done:
    # Store counts[i]
    movq %r8, (%rdx, %rcx, 8)
    
    incq %rcx
    jmp .loop
    
.done:
    ret
