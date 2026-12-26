/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Computes:
 *   for (long b = 0; b < nbins; b++) hist[b] = 0;
 *   for (long i = 0; i < n; i++)     hist[data[i]]++;
 */
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    /* Save arguments that would be clobbered by rep stosq. */
    mov    r10, rcx             /* r10 = hist                      */
    mov    r11, rdi             /* r11 = n                         */

    /* ---- Zero hist[0 .. nbins-1] -------------------------------- */
    /* rep stosq: rdi = dest, rcx = count, rax = fill value.        */
    mov    rdi, rcx             /* rdi = hist                      */
    mov    rcx, rdx             /* rcx = nbins                     */
    xor    eax, eax             /* rax = 0                         */
    rep stosq                   /* hist[0..nbins-1] = 0            */

    /* ---- Counting pass ------------------------------------------ */
    /* rcx still holds nbins from above; move data pointer around.  */
    mov    r9,  rsi             /* r9  = data                      */
    mov    rsi, rcx             /* rsi = nbins (last bin + 1)      */
    xor    eax, eax             /* rax = i = 0                     */
    test   r11, r11
    jz     .Ldone

.Lcount:
    mov    rdx, [r9 + rax*8]    /* rdx = data[i]  (bin index)      */
    inc    qword ptr [r10 + rdx*8]
    inc    rax
    cmp    rax, r11
    jb     .Lcount

.Ldone:
    ret
    .size histogram, .-histogram
