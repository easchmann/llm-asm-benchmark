    .text
    .globl histogram
histogram:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # data
    movq    %rdx, %r14          # nbins
    movq    %rcx, %r15          # hist

    # Zero out hist[0..nbins-1]
    movq    %r15, %rdi          # destination = hist
    movq    %r14, %rcx          # count = nbins
    xorl    %eax, %eax          # value = 0
    rep stosq

    # Counting loop: for i = 0 .. n-1
    movq    %r12, %rcx          # loop counter = n
    testq   %rcx, %rcx
    jz      .Ldone

.Lloop:
    movq    (%r13), %rdx        # index = data[i]
    incq    (%r15, %rdx, 8)     # hist[index]++
    addq    $8, %r13            # advance data pointer
    decq    %rcx
    jnz     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
