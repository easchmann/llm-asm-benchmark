    .text
    .globl histogram
    .type histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist ----
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rdx, %r8
    andq    $-4, %r8
    jz      .Lzero_tail
.Lzero4:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lzero4
.Lzero_tail:
    cmpq    %rdx, %rax
    jae     .Lzero_done
.Lzero1:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lzero1
.Lzero_done:
    vzeroupper

    # ---- count ----
    xorl    %eax, %eax
    movq    %rdi, %r9
    andq    $-4, %r9
    jz      .Lcnt_tail
.Lcnt4:
    movq    (%rsi,%rax,8), %r8
    movq    8(%rsi,%rax,8), %r10
    movq    16(%rsi,%rax,8), %r11
    movq    24(%rsi,%rax,8), %rdx
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lcnt4
.Lcnt_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lcnt1:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcnt1
.Ldone:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
