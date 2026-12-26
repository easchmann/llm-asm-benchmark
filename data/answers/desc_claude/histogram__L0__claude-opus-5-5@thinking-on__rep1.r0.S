    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist ----
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %r8d, %r8d
    movq    %rdx, %r9
    andq    $-4, %r9
.Lzero4:
    cmpq    %r9, %r8
    jge     .Lzero_tail
    vmovdqu %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .Lzero4
.Lzero_tail:
    cmpq    %rdx, %r8
    jge     .Lzero_done
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lzero_tail
.Lzero_done:
    vzeroupper

    # ---- count ----
    xorl    %r8d, %r8d
    movq    %rdi, %r9
    andq    $-4, %r9
.Lcnt4:
    cmpq    %r9, %r8
    jge     .Lcnt_tail
    movq    (%rsi,%r8,8), %rax
    movq    8(%rsi,%r8,8), %r10
    movq    16(%rsi,%r8,8), %r11
    movq    24(%rsi,%r8,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r8
    jmp     .Lcnt4
.Lcnt_tail:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r8
    jmp     .Lcnt_tail
.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
