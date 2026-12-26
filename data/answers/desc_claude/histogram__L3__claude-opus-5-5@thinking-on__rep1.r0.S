    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist ----
    xorl    %eax, %eax
    xorl    %r8d, %r8d
    movq    %rdx, %r9
    andq    $-4, %r9
    jz      .Lzrem
.Lz4:
    movq    %rax, (%rcx,%r8,8)
    movq    %rax, 8(%rcx,%r8,8)
    movq    %rax, 16(%rcx,%r8,8)
    movq    %rax, 24(%rcx,%r8,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lz4
.Lzrem:
    cmpq    %rdx, %r8
    jae     .Lcount
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lzrem

    # ---- count ----
.Lcount:
    xorl    %r8d, %r8d
    movq    %rdi, %r9
    andq    $-4, %r9
    jz      .Lcrem
.Lc4:
    movq    (%rsi,%r8,8), %r10
    movq    8(%rsi,%r8,8), %r11
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    movq    16(%rsi,%r8,8), %r10
    movq    24(%rsi,%r8,8), %r11
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lc4
.Lcrem:
    cmpq    %rdi, %r8
    jae     .Ldone
    movq    (%rsi,%r8,8), %r10
    incq    (%rcx,%r10,8)
    incq    %r8
    jmp     .Lcrem
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
