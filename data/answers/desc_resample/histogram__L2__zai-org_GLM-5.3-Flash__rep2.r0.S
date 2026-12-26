    .text
    .globl histogram
    .type histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64:
 *   rdi = n        (element count, >= 1)
 *   rsi = data     (pointer to n longs, values in [0, nbins-1])
 *   rdx = nbins    (bin count, >= 1)
 *   rcx = hist     (pointer to nbins longs, output only)
 */
histogram:
    /* Save the parameters we need across the two loops.
     * r8  = remaining elements (n)
     * r10 = hist base pointer (must stay fixed for indexing below)
     */
    mov    %rdi, %r8
    mov    %rcx, %r10

    /* ------------------------------------------------------------------
     * Step 1: zero the nbins entries of hist.
     * All we need is "write 0 to nbins*8 bytes"; the contents are
     * undefined on entry, so zero them with 16-byte SSE stores and
     * possibly one trailing 8-byte store for an odd bin count.
     * ------------------------------------------------------------------ */
    pxor   %xmm0, %xmm0        /* zero vector */

    mov    %rdx, %rax
    shr    $1, %rax            /* rax = nbins / 2  (full 16-byte chunks) */
    mov    %rax, %r11          /* r11 = chunk counter */
    and    $1, %edx            /* edx = nbins & 1  (odd-tail flag) */

    test   %r11, %r11
    jz     .Lztail
.Lzloop:
    movdqu %xmm0, (%rcx)       /* zero two longs at a time */
    add    $16, %rcx
    dec    %r11
    jnz    .Lzloop
.Lztail:
    test   %rdx, %rdx          /* odd nbins -> one leftover long */
    jz     .Lcount
    movq   $0, (%rcx)

    /* ------------------------------------------------------------------
     * Step 2: counting pass.
     * For each element: read value v, increment hist[v].
     * r10 = hist base, rsi walks the data array, r8 counts down.
     * ------------------------------------------------------------------ */
.Lcount:
    test   %r8, %r8
    jz     .Ldone
.Lcl:
    mov    (%rsi), %rax        /* v = *data */
    incq   (%r10,%rax,8)       /* hist[v] += 1 */
    add    $8, %rsi
    dec    %r8
    jnz    .Lcl
.Ldone:
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
