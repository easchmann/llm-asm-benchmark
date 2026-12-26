    .text
    .globl histogram
    .type histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # zero hist
    xorl    %eax, %eax
    xorl    %r8d, %r8d
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rdx, %r9
    andq    $-4, %r9
    jz      .Lzero_tail
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rdx, %r8
    jae     .Lcount
.Lzero_scalar:
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    cmpq    %rdx, %r8
    jb      .Lzero_scalar

.Lcount:
    vzeroupper
    xorl    %r8d, %r8d
    movq    %rdi, %r9
    andq    $-4, %r9
    jz      .Lcount_tail
.Lcount4:
    movq    (%rsi,%r8,8), %rax
    movq    8(%rsi,%r8,8), %rdx
    movq    16(%rsi,%r8,8), %r10
    movq    24(%rsi,%r8,8), %r11
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rdx,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lcount4
.Lcount_tail:
    cmpq    %rdi, %r8
    jae     .Ldone
.Lcount1:
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lcount1
.Ldone:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
