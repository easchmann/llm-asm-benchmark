    .globl histogram
    .type histogram, @function

histogram:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rcx, %r14      # r14 = hist
    movq    %rdx, %r11      # r11 = nbins

    # Zero out hist[0..nbins-1]
    movq    %r14, %rdi
    movq    %r11, %rcx
    xorl    %eax, %eax
    rep stosq

    # Main loop: for i in [0, n): hist[data[i]]++
    xorl    %r10d, %r10d    # r10 = i (index into data)
    movq    %r12, %r11      # r11 = n (loop count)

.loop:
    movq    (%r13, %r10, 8), %rax   # rax = data[i]
    incq    (%r14, %rax, 8)         # hist[data[i]]++
    incq    %r10
    decq    %r11
    jnz     .loop

    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size histogram, .-histogram
