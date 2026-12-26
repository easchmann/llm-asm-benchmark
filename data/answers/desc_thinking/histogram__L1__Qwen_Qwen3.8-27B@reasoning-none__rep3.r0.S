    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention for x86-64 Linux:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out the histogram array
    # hist has nbins elements, each 8 bytes
    # We need to set hist[0..nbins-1] = 0

    # Save nbins and hist for later use
    movq %rdx, %r10      # r10 = nbins
    movq %rcx, %r11      # r11 = hist
    movq %rsi, %r12      # r12 = data
    movq %rdi, %r13      # r13 = n

    # Zero out hist: use memset-like loop
    # We can use rep stosq to zero memory
    movq %r10, %rcx
    movq $0, %rax
    leaq (%r11), %rdi
    rep stosq

    # Now main loop: for i = 0 to n-1:
    #   idx = data[i]
    #   hist[idx] += 1

    # Use a loop
    testq %r13, %r13
    jz .Ldone

.Lloop:
    movslq (%r12), %rax      # rax = data[0] (sign-extended, but values are non-negative)
    addq $8, %r12            # data++
    decq %r13                # n--
    lock incq (%r11,%rax,8)  # hist[rax] += 1
    testq %r13, %r13
    jnz .Lloop

.Ldone:
    ret
