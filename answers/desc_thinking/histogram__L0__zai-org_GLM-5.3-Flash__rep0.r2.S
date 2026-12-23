/* void histogram(long n, const long *data, long nbins, long *hist)
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Register plan:
     *   %r8  = hist base pointer (kept for counting phase)
     *   %r10 = advancing pointer while zeroing (starts at hist base)
     *   %r9  = number of longs left to zero
     *   %rdi = remaining elements to count
     */
    movq    %rcx, %r8               /* hist base                          */
    movq    %rcx, %r10              /* advancing store pointer = hist     */
    movq    %rdx, %r9               /* nbins longs to zero                */

    /* ---- Zero hist[0 .. nbins-1] ---- */
    vpxor   %ymm0, %ymm0, %ymm0     /* zero vector (AVX2)                 */

.Lzero_vec:
    cmpq    $4, %r9
    jb      .Lzero_scalar
    vmovdqu %ymm0, (%r10)           /* zero 4 longs at a time             */
    addq    $32, %r10
    subq    $4, %r9
    jmp     .Lzero_vec

.Lzero_scalar:
    testq   %r9, %r9
    je      .Lzero_done
    movq    $0, (%r10)              /* zero remaining longs one by one    */
    addq    $8, %r10
    subq    $1, %r9
    jmp     .Lzero_scalar

.Lzero_done:
    vzeroupper

    /* ---- Count: for i in 0..n-1: hist[data[i]]++ ---- */
    testq   %rdi, %rdi              /* n guaranteed >= 1, but be safe     */
    je      .Ldone

.Lcount:
    movq    (%rsi), %rax            /* rax = data[i]                      */
    addq    $8, %rsi
    incq    (%r8,%rax,8)            /* hist[data[i]]++                    */
    subq    $1, %rdi
    jne     .Lcount

.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
