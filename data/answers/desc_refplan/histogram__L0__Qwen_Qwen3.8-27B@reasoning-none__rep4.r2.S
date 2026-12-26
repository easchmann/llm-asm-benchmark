/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V x86-64 ABI:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */

    .globl histogram
    .type  histogram, @function

histogram:
    /*
     * Arguments:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     */

    /*
     * First loop: zero out hist[0 .. nbins-1]
     * rax = b, from 0 to nbins-1
     */
    xor     rax, rax      /* rax = 0 */
.Lclear_loop:
    movq    $0, (%rcx,%rax,8)
    inc     rax
    cmp     rax, rdx       /* rdx = nbins */
    jne     .Lclear_loop

    /*
     * Second loop: for i = 0 to n-1
     *   hist[data[i]]++
     * rax = i, from 0 to n-1
     * r8 = data[i]
     */
    xor     rax, rax      /* rax = 0 */
.Lcount_loop:
    movq    r8, (%rsi,%rax,8)   /* r8 = data[i] */
    lock    incl    (%rcx,%r8,8)     /* hist[data[i]]++ */
    inc     rax
    cmp     rax, rdi       /* rdi = n */
    jne     .Lcount_loop

    ret

    .size histogram, .-histogram
