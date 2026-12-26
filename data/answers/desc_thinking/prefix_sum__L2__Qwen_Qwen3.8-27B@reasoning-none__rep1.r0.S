    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # rdi = n
    # rsi = a (const long *)
    # rdx = out (long *)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # r12 = n
    movq %rdi, %r12
    # r13 = a
    movq %rsi, %r13
    # r14 = out
    movq %rdx, %r14
    
    # Initialize
    xorl %eax, %eax   # rax = 0 (running sum)
    xorl %ecx, %ecx   # rcx = 0 (index i)
    
.Lloop:
    # Load a[i]
    movq (%r13, %rcx, 8), %r15
    
    # sum += a[i]
    addq %r15, %rax
    
    # out[i] = sum
    movq %rax, (%r14, %rcx, 8)
    
    # i++
    incq %rcx
    
    # Loop condition: i < n
    cmpq %r12, %rcx
    jne .Lloop
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
    
    .size prefix_sum, .-prefix_sum
