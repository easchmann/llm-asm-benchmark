    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    
    # Check if n is 0
    testq %rdi, %rdi
    je .Ldone
    
    movq %rsi, %r8      # r8 = pointer to a[i]
    movq %rdx, %r9      # r9 = pointer to out[i]
    xorl %r11d, %r11d   # r11 = s = 0 (upper 32 bits zeroed)
    
.Lloop:
    # Load a[i]
    movq (%r8), %rax    # rax = a[i]
    
    # s += a[i]
    addq %rax, %r11     # r11 = s
    
    # out[i] = s
    movq %r11, (%r9)
    
    # Increment pointers and decrement n
    addq $8, %r8
    addq $8, %r9
    decq %rdi
    
    # Loop condition
    testq %rdi, %rdi
    jne .Lloop
    
.Ldone:
    ret
