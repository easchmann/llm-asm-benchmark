    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r11

    # Zero out hist[0..nbins-1]
    movq    %rdx, %r8         # r8 = nbins
    movq    $0, %r9
    # Use zero extension for safety (though nbins >= 1)
1:  cmpq    $0, %r8
    jle     2f
    movq    $0, (%rcx,%r9,8)
    incq    %r9
    decq    %r8
    jmp     1b
2:

    # r9 = nbins, rcx = hist
    # Process each element of data
    movq    %rdi, %rax        # rax = n (loop counter)
    movq    %rsi, %rbx        # rbx = data pointer
3:  cmpq    $0, %rax
    jle     4f
    movq    (%rbx), %r11      # r11 = data[i]
    addq    $8, %rbx          # next data element
    decq    %rax              # decrement counter
    # hist[r11] += 1
    leaq    (%rcx,%r11,8), %r12   # r12 = &hist[r11]
    lock
    addq    $1, (%r12)
    jmp     3b
4:

    # Restore callee-saved registers
    popq    %r11
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
    .size histogram, .-histogram
