    .globl histogram
    .type histogram, @function
    .size histogram, . - histogram

histogram:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = data
    movq    %rdx, %r14        # r14 = nbins
    movq    %rcx, %r15        # r15 = hist

    # Zero out hist[0 .. nbins-1] using rep stosq
    xorq    %rax, %rax
    movq    %r15, %rdi
    movq    %r14, %rcx
    rep stosq

    # Main loop: hist[data[i]]++ for i = 0 .. n-1
    testq   %r12, %r12
    je      .Ldone

.Lloop:
    movq    (%r13), %rax
    incq    (%r15, %rax, 8)
    addq    $8, %r13
    decq    %r12
    jnz     .Lloop

.Ldone:
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
