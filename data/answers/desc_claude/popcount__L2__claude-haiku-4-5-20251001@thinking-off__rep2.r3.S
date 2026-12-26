.globl popcount
.type popcount, @function

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of unsigned long)
    # rdx = counts (pointer to output array of long)
    
    testq %rdi, %rdi
    jle .done
    
    xorq %rax, %rax        # rax = i = 0
    
.loop:
    cmpq %rax, %rdi
    jge .done
    
    # Load a[i]
    movq (%rsi, %rax, 8), %rcx
    
    # Count bits in rcx using Kernighan's algorithm
    xorq %r8, %r8          # r8 = count = 0
    
.count_loop:
    testq %rcx, %rcx
    jz .count_done
    
    # rcx & (rcx - 1) clears the lowest set bit
    leaq -1(%rcx), %r9
    andq %r9, %rcx
    
    # Increment count
    incq %r8
    jmp .count_loop
    
.count_done:
    # Store result in counts[i]
    movq %r8, (%rdx, %rax, 8)
    
    # Next element
    incq %rax
    jmp .loop
    
.done:
    ret
