    .text
    .globl histogram
    .type histogram, @function

histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rcx, %r12      # r12 = hist
    movq %rsi, %r13      # r13 = data
    movq %rdi, %r14      # r14 = n

    # Zero out the histogram array (nbins * 8 bytes)
    movq %rdx, %rcx      # count = nbins
    movq %r12, %rdi      # destination = hist
    xorl %eax, %eax
    rep stosq

    # Main loop: for each data element, increment the corresponding bin
    movq %r14, %rcx      # loop counter = n
    movq %r13, %rsi      # source pointer = data

.Lloop:
    movq (%rsi), %rbx            # rbx = data[i]
    addq $1, (%r12, %rbx, 8)    # hist[data[i]]++
    addq $8, %rsi
    decq %rcx
    jnz .Lloop

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size histogram, .-histogram
