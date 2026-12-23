.globl prefix_sum
prefix_sum:
    # rdi = n (element count)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    testq %rdi, %rdi
    jle .Ldone
    
    xorq %r8, %r8           # r8 = running sum
    xorq %r9, %r9           # r9 = loop index
    
.Lloop:
    cmpq %rdi, %r9
    jge .Ldone
    
    movq (%rsi, %r9, 8), %rax   # rax = a[i]
    addq %rax, %r8              # r8 += a[i]
    movq %r8, (%rdx, %r9, 8)    # out[i] = r8
    
    incq %r9
    jmp .Lloop
    
.Ldone:
    ret
