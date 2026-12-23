    .globl histogram
    .type histogram, @function

histogram:
    /*
     * void histogram(long n, const long *data, long nbins, long *hist)
     *
     * System V ABI:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     */

    /* --- Step 1: Clear hist[0 .. nbins-1] --- */
    xorl     %eax, %eax          /* b = 0 */
    movq     %rcx, %r9           /* r9 = base of hist */

    .Lclear_loop:
    cmpq     %rdx, %rax          /* compare b with nbins */
    jae      .Lclear_done        /* if b >= nbins, done */

    movq     $0, 8(%r9, %rax, 8) /* hist[b] = 0 */
    incq     %rax
    jmp      .Lclear_loop

    .Lclear_done:

    /* --- Step 2: Count occurrences --- */
    xorl     %eax, %eax          /* i = 0 */
    movq     %rcx, %r9           /* r9 = base of hist */

    .Lcount_loop:
    cmpq     %rdi, %rax          /* compare i with n */
    jae      .Lcount_done        /* if i >= n, done */

    movq     8(%rsi, %rax, 8), %r8  /* r8 = data[i] */
    incq     8(%r9, %r8, 8)         /* hist[data[i]]++ */

    incq     %rax
    jmp      .Lcount_loop

    .Lcount_done:

    /* --- Step 3: Return --- */
    ret

    .size histogram, .-histogram
