    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up local pointers/variables
    # %r12 = data pointer
    # %r13 = hist pointer
    # %r14 = n
    # %r15 = nbins
    movq    %rsi, %r12
    movq    %rcx, %r13
    movq    %rdi, %r14
    movq    %rdx, %r15

    # Initialize hist array to zero
    # We need to zero nbins * 8 bytes
    # Use rep stosq
    movq    %r15, %rcx        # rcx = nbins (number of longs to zero)
    xorl    %edx, %edx        # edx = 0
    movq    %r13, %rdi        # rdi = destination (hist)
    rep stosq
    # Now hist is zeroed

    # If n == 0, we're done
    testq   %r14, %r14
    je      .Ldone

    # Main loop: process data elements
    # %r12 = data pointer
    # %r14 = n (remaining count)
    # %r13 = hist pointer
    # %r15 = nbins (for bounds checking, though problem guarantees values are in range)

    # Simple scalar loop:
    # for each element, hist[data[i]]++
    .Lloop_head:
        testq   %r14, %r14
        je      .Ldone
        movq    (%r12), %rax      # rax = data[i]
        addq    $1, (%r13,%rax,8) # hist[data[i]]++
        addq    $8, %r12           # data pointer += 8
        decq    %r14               # n--
        jmp     .Lloop_head

    .Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size histogram, .-histogram
