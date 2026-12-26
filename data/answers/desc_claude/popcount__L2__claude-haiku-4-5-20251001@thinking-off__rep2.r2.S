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
    
    # Count population bits using POPCNT
    popcntq %rcx, %r8
    
    # Store result in counts[i]
    movq %r8, (%rdx, %rax, 8)
    
    # Next element
    incq %rax
    jmp .loop
    
.done:
    ret
