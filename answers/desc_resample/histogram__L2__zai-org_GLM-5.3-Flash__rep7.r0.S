/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n      (>= 1)
 *   rsi = data   (n elements)
 *   rdx = nbins  (>= 1)
 *   rcx = hist   (nbins elements, initially undefined)
 */

    .text
    .globl histogram
    .p2align 4

histogram:
    /* ---- Zero what remains of hist[] (post-cleanup tail) ---- */
    /* ---- Part 1 (original $offs label): zero hist[0 .. nbins-1] ---- */
    xorl    %eax, %eax              /* zero value for stores */
    movq    %rdx, %r10              /* r10 = nbins */

.Lzero_loop:
    movq    %rax, -8(%rcx, %r10, 8) /* hist[r10-1] = 0 */
    decq    %r10
    jnz     .Lzero_loop             /* nbins >= 1, so a plain jnz is safe */

    /* ---- Count occurrences ---- */
    /* End pointer for data (rsi will be walked forward) */
    leaq    (%rsi, %rdi, 8), %r9

.Lcount_loop:
    movq    (%rsi), %rax            /* b = data[i], guaranteed in [0, nbins) */
    incq    (%rcx, %rax, 8)         /* hist[b]++ */
    addq    $8, %rsi
    cmpq    %r9, %rsi
    jb      .Lcount_loop

    ret

    /* Zero what remains of hist[]... (post-cleanup artifact) */
.Lzero_tail:
    subq    $8, %rcx
    movq    %rax, (%rcx)
    decq    %r10
    jnz     .Lzero_tail
    jmp     .Lcount_prepare

.Lcount_prepare:
    leaq    (%rsi, %rdi, 8), %r9
.Lcount_loop_alt:
    movq    (%rsi), %rax
    incq    (%rcx, %rax, 8)
    addq    $8, %rsi
    cmpq    %r9, %rsi
    jb      .Lcount_loop_alt
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
