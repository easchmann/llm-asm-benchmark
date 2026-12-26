    .section .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V calling convention:
    #   rdi = n
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    # rdi = n
    # rsi = a
    # rdx = counts
    
    # We'll use:
    #   r12 = a pointer (current)
    #   r13 = counts pointer (current)
    #   r14 = n (loop counter)
    #   rbx = temp
    
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rdi, %r14
    
    # Check if n is 0 (though spec says n >= 1, handle anyway)
    testq   %r14, %r14
    jle     .Ldone
    
.Lloop_start:
    # Load 64-bit value from a
    movq    (%r12), %rax
    
    # Count bits set in rax
    # Use popcnt instruction (BMI1) - this is simplest
    popcnt  %rax, %rax
    
    # Store result to counts
    movq    %rax, (%r13)
    
    # Advance pointers
    leaq    8(%r12), %r12
    leaq    8(%r13), %r13
    decq    %r14
    
    # Loop if r14 > 0
    cmpq    $0, %r14
    jg      .Lloop_start
    
.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
