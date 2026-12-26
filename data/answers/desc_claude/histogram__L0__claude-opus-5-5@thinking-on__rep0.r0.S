# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    # ---- Phase 1: zero hist[0..nbins) ----
    vpxor   %xmm0, %xmm0, %xmm0         # clears all of ymm0
    movq    %rdx, %r8
    andq    $-8, %r8                    # r8 = nbins rounded down to a multiple of 8
    xorl    %r9d, %r9d                  # r9 = b = 0
    testq   %r8, %r8
    jz      .Lzero_tail

    .p2align 4
.Lzero8:                                # clear 8 longs (64 bytes) per iteration
    vmovdqu %ymm0, (%rcx,%r9,8)
    vmovdqu %ymm0, 32(%rcx,%r9,8)
    addq    $8, %r9
    cmpq    %r8, %r9
    jb      .Lzero8

.Lzero_tail:                            # clear the remaining 0..7 longs
    cmpq    %rdx, %r9
    jae     .Lzero_done
    .p2align 4
.Lzero1:
    movq    $0, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lzero1

.Lzero_done:
    vzeroupper

    # ---- Phase 2: count ----
    # The 2-way unrolled loop reads both indices and then does two separate
    # read-modify-write increments. If both indices are equal, the second
    # incq still sees the first one's result, so the count stays correct.
    movq    %rdi, %r8
    andq    $-2, %r8                    # r8 = n rounded down to even
    xorl    %r9d, %r9d                  # r9 = i = 0
    testq   %r8, %r8
    jz      .Lcount_tail

    .p2align 4
.Lcount2:
    movq    (%rsi,%r9,8), %rax
    movq    8(%rsi,%r9,8), %r10
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    addq    $2, %r9
    cmpq    %r8, %r9
    jb      .Lcount2

.Lcount_tail:                           # at most one element left (n odd)
    cmpq    %rdi, %r9
    jae     .Ldone
    movq    (%rsi,%r9,8), %rax
    incq    (%rcx,%rax,8)

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
