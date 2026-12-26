/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V argument registers:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Counts how many times each value 0..nbins-1 occurs in data and
 * stores the count for value b in hist[b].
 */
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    /* ---- 1. clear hist: hist[b] = 0 for b in [0, nbins) ---- */
    xorl %eax, %eax                 /* b = 0 */
.Lclear:
    movq $0, (%rcx,%rax,8)          /* hist[b] = 0 */
    incq %rax                       /* b++ */
    cmpq %rax, %rdx                 /* while (b != nbins) */
    jne  .Lclear

    /* ---- 2. count: for i in [0, n) hist[data[i]]++ ---- */
    xorl %eax, %eax                 /* i = 0 */
.Lcount:
    movq (%rsi,%rax,8), %r8         /* r8 = data[i] (0 <= r8 < nbins) */
    incq (%rcx,%r8,8)               /* hist[r8]++ */
    incq %rax                       /* i++ */
    cmpq %rax, %rdi                 /* while (i != n) */
    jne  .Lcount

    /* ---- 3. return ---- */
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
