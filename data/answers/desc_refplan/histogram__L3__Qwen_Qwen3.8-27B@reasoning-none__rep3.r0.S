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
    /*
     * We loop over bins, storing 0 at hist + 8*b for b in [0, nbins).
     * Use rax as loop index, r9 as a temp for the pointer to hist[b].
     */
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
    /*
     * For i in [0, n):
     *   r8 = data[i]
     *   hist[r8]++
     *
     * Use rax as loop index (i), rsi = data base, rcx = hist base.
     */
    xorl     %eax, %eax          /* i = 0 */
    movq     %rcx, %r9           /* r9 = base of hist (for scatter) */

    .Lcount_loop:
    cmpq     %rdi, %rax          /* compare i with n */
    jae      .Lcount_done        /* if i >= n, done */

    movq     8(%rsi, %rax, 8), %r8  /* r8 = data[i] */
    lock incq 8(%r9, %r8, 8)       /* hist[data[i]]++ */

    incq     %rax
    jmp      .Lcount_loop

    .Lcount_done:

    /* --- Step 3: Return --- */
    ret

    .size histogram, .-histogram
