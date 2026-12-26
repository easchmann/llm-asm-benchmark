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
     *
     * Save arguments we need across both loops
     */
    mov     r10, rdi      /* r10 = n */
    mov     r9, rsi       /* r9 = data */
    mov     r11, rdx      /* r11 = nbins */
    /* rcx already holds hist */

    /*
     * First loop: zero out hist[0 .. nbins-1]
     * rax = b, from 0 to r11-1
     */
    xor     rax, rax      /* rax = 0 */
.Lclear_loop:
    movq    (%rcx,%rax,8), $0
    inc     rax
    cmp     rax, r11
    jne     .Lclear_loop

    /*
     * Second loop: for i = 0 to n-1
     *   hist[data[i]]++
     */
    xor     rax, rax      /* rax = i = 0 */
.Lcount_loop:
    movq    r8, (%r9,%rax,8)   /* r8 = data[i] */
    lock incl (%rcx,%r8,8)     /* hist[data[i]]++ */
    inc     rax
    cmp     rax, r10
    jne     .Lcount_loop

    ret

    .size histogram, .-histogram
