    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* for (b = 0; b < nbins; b++) hist[b] = 0; */
    xorl    %eax, %eax              /* b = 0 */
.Lclear:
    movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
    addq    $1, %rax                /* b++ */
    cmpq    %rdx, %rax              /* b < nbins ? */
    jb      .Lclear

    /* for (i = 0; i < n; i++) hist[data[i]]++; */
    xorl    %eax, %eax              /* i = 0 */
.Lcount:
    movq    (%rsi,%rax,8), %r8      /* r8 = data[i] */
    addq    $1, (%rcx,%r8,8)        /* hist[data[i]]++ */
    addq    $1, %rax                /* i++ */
    cmpq    %rdi, %rax              /* i < n ? */
    jb      .Lcount

    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
