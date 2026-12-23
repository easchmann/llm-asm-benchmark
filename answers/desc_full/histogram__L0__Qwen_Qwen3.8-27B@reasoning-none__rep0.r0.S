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
    # Use a loop to zero out the hist array
    movq    %r15, %rax        # rax = nbins (number of longs to zero)
    xorl    %edx, %edx        # edx = 0
    # Zero out using rep stosq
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

    # We'll process elements one at a time (or a few at a time with vector loads)
    # Let's try to vectorize: load multiple data values, but we can't easily
    # do scatter adds without AVX-512 or explicit scatter.
    # So let's process in small batches using scalar loads but unroll a bit.

    # Simple scalar loop:
    # for each element, hist[data[i]]++

    # Let's use a simple loop
    jmp     .Lloop_head

.Lloop_body:
    # Process 1 element
    movq    (%r12), %rax      # rax = data[i]
    addq    $1, (%r13,%rax,8) # hist[data[i]]++
    addq    $8, %r12           # data pointer += 8
    decq    %r14               # n--
    jne     .Lloop_head

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lloop_head:
    testq   %r14, %r14
    je      .Ldone
    jmp     .Lloop_body

    .size histogram, .-histogram
