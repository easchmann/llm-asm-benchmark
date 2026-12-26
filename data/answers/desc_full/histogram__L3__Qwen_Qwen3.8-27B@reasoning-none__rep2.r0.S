/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Counts occurrences of each value in data[0..n-1] and stores
 * counts in hist[0..nbins-1].
 */

    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* System V x86-64 calling convention:
     * rdi = n
     * rsi = data
     * rdx = nbins
     * rcx = hist
     */

    /* First zero out the histogram */
    movq    $0, %rax
    movq    $0, %r8
    movq    %rdx, %r9        /* r9 = nbins (save) */
zero_loop:
    cmpq    %r8, %r9
    je      zero_done
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    jmp     zero_loop
zero_done:

    /* Now iterate over data and increment hist[data[i]] */
    movq    %rdi, %r11       /* r11 = n (save) */
    movq    $0, %r10         /* r10 = index i */
    /* %rsi = data, %rcx = hist */

count_loop:
    cmpq    %r11, %r10
    je      count_done
    /* val = data[i] */
    movq    (%rsi,%r10,8), %r12
    /* hist[val]++ */
    movq    (%rcx,%r12,8), %r13
    incq    %r13
    movq    %r13, (%rcx,%r12,8)
    incq    %r10
    jmp     count_loop
count_done:

    ret

    .size histogram, .-histogram
