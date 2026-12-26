    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero hist[0..nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    movq    %rdx, %r8
    andq    $-4, %r8                # nbins rounded down to multiple of 4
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
    movq    %rdi, %r8
    andq    $-2, %r8                # n rounded down to multiple of 2
    jz      .Lcnt_tail
.Lcnt2:
    movq    (%rsi,%rax,8), %r9
    movq    8(%rsi,%rax,8), %r10
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    addq    $2, %rax
    cmpq    %r8, %rax
    jb      .Lcnt2
.Lcnt_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
    movq    (%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
