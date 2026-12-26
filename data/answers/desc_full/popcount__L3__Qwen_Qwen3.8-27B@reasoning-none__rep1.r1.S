    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V x86-64 calling convention:
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = a
    movq    %rdx, %r14        # r14 = counts

    # We'll process 2 elements at a time using 64-bit loads and POPCNT
    # rax = counter (i)
    # We'll use rax as the index, r8/r9 for temporary values
    # Actually let's use a simpler approach:
    # Loop with index in rbx

    xorl    %ebx, %ebx        # i = 0

.Lloop:
    # Check if we've processed all elements
    cmpq    %rbx, %r12
    jge     .Lend

    # Load a[i] (64-bit unsigned)
    movq    (%r13, %rbx, 8), %rax

    # Count set bits
    popcntq %rax, %rax

    # Store to counts[i]
    movq    %rax, (%r14, %rbx, 8)

    incq    %rbx
    jmp     .Lloop

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
