    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Arguments:
       rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Clear all nbins output elements. */
    movq    %rcx, %r8
    movq    %rdx, %r9
.Lclear_hist:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lclear_hist

    /* Count each input value. */
.Lcount:
    movq    (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lcount

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
