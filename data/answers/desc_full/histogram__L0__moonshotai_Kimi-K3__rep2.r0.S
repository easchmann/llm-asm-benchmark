/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * n >= 1, nbins >= 1, 0 <= data[i] < nbins, data and hist do not overlap.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4

histogram:
    /* ---- Zero hist[0 .. nbins-1] ---- */
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %rdx, %rax
    andq    $-4, %rax               /* rax = nbins rounded down to multiple of 4 */
    xorl    %r8d, %r8d              /* r8 = b */

.Lzero_vec:
    cmpq    %rax, %r8
    jae     .Lzero_tail
    vmovdqu %ymm0, (%rcx,%r8,8)     /* store 4 zeros */
    addq    $4, %r8
    jmp     .Lzero_vec

.Lzero_tail:                        /* 0..3 leftover elements */
    cmpq    %rdx, %r8
    jae     .Lcount_setup
    movq    $0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lzero_tail

    /* ---- Count: hist[data[i]]++ for i in [0, n) ---- */
.Lcount_setup:
    movq    %rdi, %rax
    andq    $-4, %rax               /* elements covered by the 4x unrolled loop */
    xorl    %r8d, %r8d              /* r8 = i */

.Lcount_4:
    cmpq    %rax, %r8
    jae     .Lcount_tail
    movq    (%rsi,%r8,8),   %r9
    movq    8(%rsi,%r8,8),  %r10
    movq    16(%rsi,%r8,8), %r11
    movq    24(%rsi,%r8,8), %rdx
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r8
    jmp     .Lcount_4

.Lcount_tail:                       /* 0..3 leftover elements */
    cmpq    %rdi, %r8
    jae     .Ldone
    movq    (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    incq    %r8
    jmp     .Lcount_tail

.Ldone:
    vzeroupper
    ret

    .size   histogram, .-histogram

#if defined(__linux__) && defined(__ELF__)
    .section .note.GNU-stack,"",%progbits
#endif
