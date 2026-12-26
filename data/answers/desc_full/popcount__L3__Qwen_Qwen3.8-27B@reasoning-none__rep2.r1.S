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
    
    # Loop: for each element
.Lloop_start:
    testq   %r12, %r12
    jz      .Lloop_end
    
    # Load the 64-bit value from a
    movq    (%r13), %rax
    
    # Compute popcount of %rax into %rcx
    # Using the standard popcount algorithm
    
    # We'll use %rcx for the result, %r8 and %r9 as temporaries
    
    movq    %rax, %rcx
    
    # Step 1: count pairs of bits
    # rcx = (rcx & 0x5555555555555555) + ((rcx >> 1) & 0x5555555555555555)
    movq    %rcx, %r8
    andq    $0x5555555555555555, %r8
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    addq    %rcx, %r8
    
    # Step 2: count groups of 4 bits
    # r8 = (r8 & 0x3333333333333333) + ((r8 >> 2) & 0x3333333333333333)
    movq    %r8, %rcx
    andq    $0x3333333333333333, %rcx
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    addq    %r8, %rcx
    
    # Step 3: count groups of 8 bits
    # rcx = (rcx & 0x0F0F0F0F0F0F0F0F) + ((rcx >> 4) & 0x0F0F0F0F0F0F0F0F)
    movq    %rcx, %r8
    andq    $0x0F0F0F0F0F0F0F0F, %r8
    shrq    $4, %rcx
    andq    $0x0F0F0F0F0F0F0F0F, %rcx
    addq    %rcx, %r8
    
    # Step 4: count groups of 16 bits
    # r8 = (r8 & 0x00FF00FF00FF00FF) + ((r8 >> 8) & 0x00FF00FF00FF00FF)
    movq    %r8, %rcx
    andq    $0x00FF00FF00FF00FF, %rcx
    shrq    $8, %r8
    andq    $0x00FF00FF00FF00FF, %r8
    addq    %r8, %rcx
    
    # Step 5: count groups of 32 bits
    # rcx = (rcx & 0x0000FFFF0000FFFF) + ((rcx >> 16) & 0x0000FFFF0000FFFF)
    movq    %rcx, %r8
    andq    $0x0000FFFF0000FFFF, %r8
    shrq    $16, %rcx
    andq    $0x0000FFFF0000FFFF, %rcx
    addq    %rcx, %r8
    
    # Step 6: final count
    # r8 = (r8 & 0x00000000FFFFFFFF) + ((r8 >> 32) & 0x00000000FFFFFFFF)
    movq    %r8, %rcx
    andq    $0x00000000FFFFFFFF, %rcx
    shrq    $32, %r8
    andq    $0x00000000FFFFFFFF, %r8
    addq    %r8, %rcx
    
    # Now %rcx has the popcount
    # Store it in counts
    movq    %rcx, (%r14)
    
    # Advance pointers
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    
    jmp     .Lloop_start
    
.Lloop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
