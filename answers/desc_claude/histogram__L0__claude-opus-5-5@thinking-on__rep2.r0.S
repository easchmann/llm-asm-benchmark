# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    # ---- zero hist[0..nbins) ----
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    movq    %rdx, %r8
    andq    $-4, %r8                # number of elements handled 4 at a time
    jz      .Lztail
    .p2align 4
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
    andq    $-2, %r8                # pairs
    jz      .Lhtail
    .p2align 4
.Lh2:
    movq    (%rsi,%rax,8), %r9
    movq    8(%rsi,%rax,8), %r10
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    addq    $2, %rax
    cmpq    %r8, %rax
    jb      .Lh2
.Lhtail:
    cmpq    %rdi, %rax
    jae     .Ldone
    movq    (%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
