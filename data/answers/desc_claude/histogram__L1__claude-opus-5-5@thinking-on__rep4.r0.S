# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    # ---- clear hist[0..nbins-1] ----
    pxor    %xmm0, %xmm0
    xorl    %r9d, %r9d              # r9 = index into hist

    # Clear 8 elements (64 bytes) per iteration while they fit.
    movq    %rdx, %r10
    andq    $-8, %r10               # r10 = nbins rounded down to a multiple of 8
    jz      .Lzero_tail
    .p2align 4
.Lzero8:
    movdqu  %xmm0,   (%rcx,%r9,8)
    movdqu  %xmm0, 16(%rcx,%r9,8)
    movdqu  %xmm0, 32(%rcx,%r9,8)
    movdqu  %xmm0, 48(%rcx,%r9,8)
    addq    $8, %r9
    cmpq    %r10, %r9
    jb      .Lzero8

    # Clear the remaining 0..7 elements one at a time.
.Lzero_tail:
    cmpq    %rdx, %r9
    jae     .Lcount
    .p2align 4
.Lzero1:
    movq    $0, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lzero1

    # ---- count ----
.Lcount:
    xorl    %r9d, %r9d              # r9 = i
    movq    %rdi, %r10
    andq    $-4, %r10               # r10 = n rounded down to a multiple of 4
    jz      .Lcount_tail

    # Unrolled by 4.
    .p2align 4
.Lcount4:
    movq      (%rsi,%r9,8), %rax
    movq     8(%rsi,%r9,8), %r8
    movq    16(%rsi,%r9,8), %r11
    movq    24(%rsi,%r9,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r9
    cmpq    %r10, %r9
    jb      .Lcount4

    # Handle the remaining 0..3 elements one at a time.
.Lcount_tail:
    cmpq    %rdi, %r9
    jae     .Ldone
    .p2align 4
.Lcount1:
    movq    (%rsi,%r9,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lcount1

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
