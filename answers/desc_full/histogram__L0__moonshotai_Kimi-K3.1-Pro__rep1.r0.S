    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Zero hist[0..nbins-1]. */
    xorl    %eax, %eax
.Lzero:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lzero

    /* Accumulate hist[data[i]] for i = 0..n-1. */
    xorl    %eax, %eax
.Laccumulate:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Laccumulate

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
