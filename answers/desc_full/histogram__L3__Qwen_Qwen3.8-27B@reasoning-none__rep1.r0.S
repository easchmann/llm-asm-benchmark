    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out hist[0..nbins-1]
    movq    %rdx, %rax        # rax = nbins
    movq    $0, %r8
1:  cmpq    $0, %rax
    jle     2f
    movq    $0, 8*(%rcx,%r8,8)
    incq    %r8
    decq    %rax
    jmp     1b
2:

    # r8 = nbins, rcx = hist
    # Process each element of data
    movq    %rdi, %rax        # rax = n (loop counter)
    movq    %rsi, %rbx        # rbx = data pointer
3:  cmpq    $0, %rax
    jle     4f
    movq    (%rbx), %r11      # r11 = data[i]
    addq    $8, %rbx          # next data element
    decq    %rax              # decrement counter
    # hist[r11] += 1
    leaq    8*(%rcx,%r11,8), %r12   # r12 = &hist[r11]
    movq    (%r12), %r13      # r13 = hist[r11]
    addq    $1, %r13
    movq    %r13, (%r12)
    jmp     3b
4:

    ret
    .size histogram, .-histogram
