    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- zero the histogram ----
    xorl    %eax, %eax
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rdx, %r9
    andq    $-4, %r9                # nbins rounded down to multiple of 4
    jz      .Lzero_tail
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rdx, %rax
    jae     .Lzero_done
.Lzero_scalar:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lzero_scalar
.Lzero_done:
    vzeroupper

    # ---- count ----
    xorl    %eax, %eax
    movq    %rdi, %r9
    andq    $-2, %r9                # n rounded down to multiple of 2
    jz      .Lcount_tail
.Lcount2:
    movq    (%rsi,%rax,8), %r8
    movq    8(%rsi,%rax,8), %r10
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r10,8)
    addq    $2, %rax
    cmpq    %r9, %rax
    jb      .Lcount2
.Lcount_tail:
    cmpq    %rdi, %rax
    jae     .Ldone
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
