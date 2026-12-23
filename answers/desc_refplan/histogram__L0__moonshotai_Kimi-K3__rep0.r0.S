    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Loop 1: hist[b] = 0 for b in [0, nbins) */
    xorl    %eax, %eax              /* b = 0 */
.Lclear:
    movq    $0, (%rcx,%rax,8)       /* hist[b] = 0 */
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lclear

    /* Loop 2: hist[data[i]]++ for i in [0, n) */
    xorl    %eax, %eax              /* i = 0 */
.Lcount:
    movq    (%rsi,%rax,8), %r8      /* r8 = data[i] */
    incq    (%rcx,%r8,8)            /* hist[data[i]]++ */
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcount

    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
