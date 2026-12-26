    .text
    .globl popcount
    .type popcount, @function
    .size popcount, .-popcount

popcount:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = a (const unsigned long *)
    #   %rdx = counts (long *)
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Set up loop variables
    # %r12 = n (count remaining)
    # %r13 = pointer to a
    # %r14 = pointer to counts
    
    movq    %rsi, %r13       # r13 = a
    movq    %rdx, %r14       # r14 = counts
    movq    %rdi, %r12       # r12 = n (loop counter)
    
    # Check if n is 0
    testq   %r12, %r12
    jz      .Lpopcount_done
    
    # Process elements
.Lloop_start:
    # Load the 64-bit value from a
    movq    (%r13), %rax
    
    # Compute popcount using hardware instruction
    # POPCNT instruction counts set bits
    popcntq %rax, %rax
    
    # Store it in counts
    movq    %rax, (%r14)
    
    # Advance pointers
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    
    # Check if more elements
    testq   %r12, %r12
    jnz     .Lloop_start
    
.Lpopcount_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
