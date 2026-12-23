    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention for x86-64 Linux:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # We will use callee-saved registers, so we must save and restore them.
    # Let's use r10, r11, r12, r13 as local temps, but we need to push them.

    pushq %r10
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r10      # r10 = nbins
    movq %rcx, %r11      # r11 = hist
    movq %rsi, %r12      # r12 = data
    movq %rdi, %r13      # r13 = n

    # Zero out hist: use rep stosq to zero memory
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
    movslq (%r12), %r14   # r14 = data[i] (sign-extended, but values are non-negative)
    addq $8, %r12         # data++
    decq %r13             # n--
    lock incq (%r11,%r14,8)  # hist[idx] += 1
    testq %r13, %r13
    jnz .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    ret
