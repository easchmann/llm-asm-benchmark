/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V x86-64 ABI:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * The function clears hist[0..nbins-1] to zero, then for each element
 * in data increments hist[data[i]].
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
     * We'll use:
     *   rax = loop counter / index
     *   rbx = save hist pointer (so we don't clobber rcx before we're done)
     *   r8  = temp for data value
     *   r9  = save data pointer
     *   r10 = save n
     *   r11 = save nbins
     *
     * Actually, let me re-plan the register usage more carefully.
     *
     * After clearing, we need hist and data for the counting loop.
     * Let's save the key pointers and sizes:
     *   rdi -> n  (we need this for the second loop)
     *   rsi -> data
     *   rdx -> nbins (only needed for first loop)
     *   rcx -> hist
     *
     * First loop: clear hist[0..nbins-1]
     *   Use rax as counter, rcx as base for hist.
     *   Store 0 at [rcx + rax*8] for rax = 0 to nbins-1.
     *
     * Second loop: count
     *   Use rax as index i, rsi as data base, rcx as hist base.
     *   r8 = data[i] = *(long*)(rsi + rax*8)
     *   *(long*)(rcx + r8*8)++
     */

    /* Save arguments we need across both loops */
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
    mov     QWORD PTR [rcx + rax*8], 0
    inc     rax
    cmp     rax, r11
    jne     .Lclear_loop

    /*
     * Second loop: for i = 0 to n-1
     *   hist[data[i]]++
     */
    xor     rax, rax      /* rax = i = 0 */
.Lcount_loop:
    mov     r8, QWORD PTR [r9 + rax*8]   /* r8 = data[i] */
    lock inc QWORD PTR [rcx + r8*8]      /* hist[data[i]]++ */
    inc     rax
    cmp     rax, r10
    jne     .Lcount_loop

    ret

    .size histogram, .-histogram
