# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---- zero hist[0..nbins) ----
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    movq    %rdx, %r9
    andq    $-4, %r9                 # nbins rounded down to multiple of 4
    jz      .Lzero_tail
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rdx, %rax
    jae     .Lcount_start
.Lzero_scalar:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lzero_scalar

.Lcount_start:
    vzeroupper
    # ---- count ----
    xorl    %eax, %eax
    movq    %rdi, %r9
    andq    $-4, %r9                 # n rounded down to multiple of 4
    jz      .Lcount_tail
.Lcount4:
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
    jb      .Lcount4
.Lcount_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lcount1:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcount1
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
