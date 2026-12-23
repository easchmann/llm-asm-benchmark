# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # Zero the histogram (nbins >= 1)
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
    movq    %rdx, %r9
    andq    $-4, %r9                # r9 = nbins rounded down to multiple of 4
    jz      .Lzero_tail
.Lzero4:
    movdqu  %xmm0, (%rcx,%rax,8)
    movdqu  %xmm0, 16(%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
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
    # Count occurrences (n >= 1)
    xorl    %eax, %eax
    movq    %rdi, %r9
    andq    $-2, %r9                # r9 = n rounded down to even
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
