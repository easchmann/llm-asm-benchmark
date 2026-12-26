/* void histogram(long n, const long *data, long nbins, long *hist)
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 */
    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Keep hist base in %r8 (advanced as we zero it), nbins in %r9. */
    movq    %rcx, %r8               /* hist pointer                      */
    movq    %rdx, %r9               /* nbins remaining to zero           */

    /* ---- Zero hist[0 .. nbins-1] ---- */
    vpxor   %ymm0, %ymm0, %ymm0     /* zero vector (AVX2)                */

.Lzero_vec:
    cmpq    $4, %r9
    jb      .Lzero_scalar
    vmovdqu %ymm0, (%r8)            /* zero 4 longs at a time            */
    addq    $32, %r8
    subq    $4, %r9
    jmp     .Lzero_vec

.Lzero_scalar:
    testq   %r9, %r9
    je      .Lzero_done
    movq    $0, (%r8)               /* zero remaining longs one by one   */
    addq    $8, %r8
    subq    $1, %r9
    jmp     .Lzero_scalar

.Lzero_done:
    vzeroupper

    /* ---- Count: for i in 0..n-1: hist[data[i]]++ ---- */
    testq   %rdi, %rdi              /* n guaranteed >= 1, but be safe    */
    je      .Ldone

.Lcount:
    movq    (%rsi), %rax            /* rax = data[i]                     */
    addq    $8, %rsi
    incq    (%r8,%rax,8)            /* hist[data[i]]++                   */
    subq    $1, %rdi
    jne     .Lcount

.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
