# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---- zero hist[0..nbins) ----
    xorl    %eax, %eax
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rdx, %r8
    andq    $-4, %r8                # nbins rounded down to a multiple of 4
    jz      .Lzero_tail
.Lzero4:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lzero4
.Lzero_tail:
    cmpq    %rdx, %rax
    jae     .Lcount_start
.Lzero1:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lzero1

.Lcount_start:
    vzeroupper
    # ---- count, 4 elements per iteration ----
    xorl    %eax, %eax
    movq    %rdi, %r8
    andq    $-4, %r8
    jz      .Lcount_tail
.Lcount4:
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
    jb      .Lcount4
.Lcount_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lcount1:
    movq    (%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcount1
.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
