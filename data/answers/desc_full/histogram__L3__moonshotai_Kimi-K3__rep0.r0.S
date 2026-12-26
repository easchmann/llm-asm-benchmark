/* histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Counts occurrences of each value 0..nbins-1 in data[0..n-1]
 * and stores the counts in hist[0..nbins-1].
 */

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---------- Phase 1: zero hist[0 .. nbins-1] ---------- */
    movq    %rcx, %r8               /* r8  = p (cursor into hist)   */
    leaq    (%rcx,%rdx,8), %r9      /* r9  = end = hist + nbins     */
    pxor    %xmm0, %xmm0            /* xmm0 = 0                     */

.Lzero_vec:
    leaq    32(%r8), %r10           /* p + 4 elements               */
    cmpq    %r9, %r10               /* p + 4 > end ?                */
    ja      .Lzero_tail
    movups  %xmm0, (%r8)            /* store 2 zeroed longs         */
    movups  %xmm0, 16(%r8)          /* store 2 more zeroed longs    */
    addq    $32, %r8
    jmp     .Lzero_vec

.Lzero_tail:
    cmpq    %r9, %r8
    jae     .Lzero_done
    movq    $0, (%r8)
    addq    $8, %r8
    jmp     .Lzero_tail

.Lzero_done:

    /* ---------- Phase 2: count occurrences ---------- */
    xorq    %rax, %rax              /* i = 0                        */
    movq    %rdi, %r10
    andq    $-4, %r10               /* r10 = n rounded down to / 4  */

.Lcount4:
    cmpq    %r10, %rax
    jae     .Lcount_rem_check
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    movq    8(%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
    movq    16(%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    movq    24(%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
    addq    $4, %rax
    jmp     .Lcount4

.Lcount_rem_check:
    cmpq    %rdi, %rax
    jae     .Ldone

.Lcount_rem:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcount_rem

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
