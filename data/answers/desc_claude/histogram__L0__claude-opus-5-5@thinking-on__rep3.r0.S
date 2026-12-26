    .text
    .globl histogram
    .type histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist ----
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %r8d, %r8d
    movq    %rdx, %r9
    andq    $-4, %r9              # r9 = nbins rounded down to multiple of 4
    jz      .Lzero_tail
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rdx, %r8
    jae     .Lzero_done
.Lzero_scalar:
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    cmpq    %rdx, %r8
    jb      .Lzero_scalar
.Lzero_done:
    vzeroupper

    # ---- count ----
    xorl    %r8d, %r8d
    movq    %rdi, %r9
    andq    $-4, %r9              # r9 = n rounded down to multiple of 4
    jz      .Lcnt_tail
.Lcnt_vec:
    movq    (%rsi,%r8,8), %rax
    movq    8(%rsi,%r8,8), %r10
    movq    16(%rsi,%r8,8), %r11
    movq    24(%rsi,%r8,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lcnt_vec
.Lcnt_tail:
    cmpq    %rdi, %r8
    jae     .Lcnt_done
.Lcnt_scalar:
    movq    (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lcnt_scalar
.Lcnt_done:
    ret
    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
