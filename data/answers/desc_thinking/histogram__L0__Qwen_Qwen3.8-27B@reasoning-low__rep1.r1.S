    .text
    .globl histogram
    .type histogram, @function
    .align 16

histogram:
    # System V AMD64: rdi=n, rsi=data, rdx=nbins, rcx=hist
    # Callee-saved registers used: r12 (n), r14 (nbins), r15 (hist)

    pushq   %rbp
    pushq   %r12
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # --- Zero hist[0..nbins-1] ---
    movq    %r14, %rcx
    movq    %r15, %rdi
    xorl    %eax, %eax
    rep stosq

    # --- Main loop: for i = 0..n-1, hist[data[i]]++ ---
    testq   %r12, %r12
    je      .Lhist_done

    movq    %rsi, %r8       # r8 = data pointer (advancing)
    movq    %r12, %rcx      # rcx = loop counter = n

.Lhist_loop:
    movq    (%r8), %r9
    incq    (%r15, %r9, 8)
    addq    $8, %r8
    decq    %rcx
    jne     .Lhist_loop

.Lhist_done:
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbp
    ret

    .size histogram, .Lhist_done - histogram
