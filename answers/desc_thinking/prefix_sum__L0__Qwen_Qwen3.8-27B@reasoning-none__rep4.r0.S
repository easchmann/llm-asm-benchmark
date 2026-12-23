    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    pushq %rbp
    movq %rsp, %rbp
    # %rdi = n, %rsi = a, %rdx = out
    
    # Check if n is 0 (though spec says n >= 1, be safe)
    cmpq $0, %rdi
    je .Ldone
    
    # Set up loop pointers
    movq %rsi, %r8      # r8 = pointer to a[i]
    movq %rdx, %r9      # r9 = pointer to out[i]
    movq %rdi, %r10     # r10 = i (counter)
    xorl %eax, %eax     # s = 0
    
.Lloop:
    # Load a[i]
    movq (%r8), %rax    # rax = a[i]
    
    # s += a[i]
    addq %rax, %rdx     # Wait, rdx is out pointer. Let me use another register.
    
    # Let me redo the register usage:
    # rdi = n
    # rsi = a
    # rdx = out
    # r8 = a pointer (current)
    # r9 = out pointer (current)
    # r10 = i (counter)
    # r11 = s (running sum)
    
    # Actually let me restart with cleaner register usage:
    
    # rdi = n
    # rsi = a
    # rdx = out
    # r8 = a[i] pointer
    # r9 = out[i] pointer
    # r10 = i
    # r11 = s
    
    # s += a[i]
    addq %rax, %r11
    
    # out[i] = s
    movq %r11, (%r9)
    
    # Increment pointers and counter
    addq $8, %r8
    addq $8, %r9
    incq %r10
    
    # Loop condition
    cmpq %rdi, %r10
    jl .Lloop
    
.Ldone:
    popq %rbp
    ret
