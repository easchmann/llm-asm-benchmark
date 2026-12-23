    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist[0..nbins) ----
    xorl    %eax, %eax
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rdx, %r8
    andq    $-4, %r8
    jz      .Lztail
.Lz4:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lz4
.Lztail:
    cmpq    %rdx, %rax
    jae     .Lzdone
.Lz1:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lz1
.Lzdone:
    vzeroupper

    # ---- count ----
    xorl    %eax, %eax
    movq    %rdi, %r8
    andq    $-4, %r8
    jz      .Lhtail
.Lh4:
    movq    (%rsi,%rax,8), %r9
    movq    8(%rsi,%rax,8), %r10
    movq    16(%rsi,%rax,8), %r11
    movq    24(%rsi,%rax,8), %rdx
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lh4
.Lhtail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lh1:
    movq    (%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lh1
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
