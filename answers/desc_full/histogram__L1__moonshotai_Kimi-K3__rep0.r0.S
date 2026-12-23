    .text
    .globl histogram
    .type histogram, @function
histogram:
    movq    %rcx, %r8        /* save hist */
    movq    %rdi, %r9        /* save n */

    /* zero hist[0 .. nbins-1] */
    movq    %r8, %rdi
    movq    %rdx, %rcx
    xorl    %eax, %eax
    rep     stosq

    /* accumulate counts */
    movq    %r8, %rdx        /* hist */
.Lloop:
    movq    (%rsi), %rax
    addq    $1, (%rdx,%rax,8)
    addq    $8, %rsi
    subq    $1, %r9
    jne     .Lloop

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
