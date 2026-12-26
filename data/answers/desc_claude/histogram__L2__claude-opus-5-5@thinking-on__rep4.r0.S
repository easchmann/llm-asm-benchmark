    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- Zero hist[0..nbins) ----
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %r9d, %r9d              # i = 0
    movq    %rdx, %r8
    subq    $16, %r8                # last start index for a 16-qword block
    jl      .Lzero_tail4
.Lzero16:
    vmovdqu %ymm0,   (%rcx,%r9,8)
    vmovdqu %ymm0, 32(%rcx,%r9,8)
    vmovdqu %ymm0, 64(%rcx,%r9,8)
    vmovdqu %ymm0, 96(%rcx,%r9,8)
    addq    $16, %r9
    cmpq    %r8, %r9
    jle     .Lzero16
.Lzero_tail4:
    leaq    -4(%rdx), %r8
    cmpq    %r8, %r9
    jg      .Lzero_tail1
.Lzero4:
    vmovdqu %ymm0, (%rcx,%r9,8)
    addq    $4, %r9
    cmpq    %r8, %r9
    jle     .Lzero4
.Lzero_tail1:
    cmpq    %rdx, %r9
    jge     .Lcount_start
.Lzero1:
    movq    $0, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lzero1

    # ---- Count ----
.Lcount_start:
    vzeroupper
    xorl    %r9d, %r9d              # i = 0
    leaq    -4(%rdi), %r8
    cmpq    %r8, %r9
    jg      .Lcount_tail
.Lcount4:
    movq    (%rsi,%r9,8), %rax
    movq    8(%rsi,%r9,8), %r10
    movq    16(%rsi,%r9,8), %r11
    movq    24(%rsi,%r9,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r9
    cmpq    %r8, %r9
    jle     .Lcount4
.Lcount_tail:
    cmpq    %rdi, %r9
    jge     .Ldone
.Lcount1:
    movq    (%rsi,%r9,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lcount1
.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
