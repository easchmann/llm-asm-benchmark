/* call-id: 375001 */
/*
 * histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 / Linux:
 *     %rdi = n      (number of elements in data, >= 1)
 *     %rsi = data   (each value is in [0, nbins-1])
 *     %rdx = nbins  (number of bins, >= 1)
 *     %rcx = hist   (output only; initial contents undefined)
 *
 * Effect:
 *     for (b = 0; b < nbins; ++b) hist[b] = 0;
 *     for (i = 0; i < n;     ++i) ++hist[data[i]];
 *
 * Uses only SSE2 (baseline for x86-64).  No calls, no stack use,
 * no callee-saved registers modified.  Position independent.
 * Scratch: %rax, %r8-%r11, %xmm0 (all caller-saved).
 */

    .text
    .p2align 4
    .globl  histogram
    .type   histogram, @function

histogram:
    /* ---------------- zero hist[0 .. nbins-1] ---------------- */

    pxor    %xmm0, %xmm0            /* all-zero 128-bit vector */

    movq    %rcx, %r10              /* r10 = write cursor into hist */
    movq    %rdx, %rax
    shlq    $3, %rax                /* rax = nbins*8 = bytes to clear */
    movq    %rax, %r11
    shrq    $5, %r11                /* r11 = number of 32-byte groups */
    testq   %r11, %r11
    jz      .Lzero16
.Lzero32:
    movdqu  %xmm0, (%r10)
    movdqu  %xmm0, 16(%r10)
    addq    $32, %r10
    decq    %r11
    jne     .Lzero32
.Lzero16:
    testq   $16, %rax               /* a 16-byte tail? (nbins even but not mult of 4) */
    jz      .Lzero8
    movdqu  %xmm0, (%r10)
    addq    $16, %r10
.Lzero8:
    testq   $8, %rax                /* a single qword tail? (nbins odd) */
    jz      .Lcount
    movq    $0, (%r10)

    /* ---------------- tally: hist[data[i]]++ ---------------- */
    .p2align 4
.Lcount:
    xorl    %r8d, %r8d              /* r8 = i = 0 */
    movq    %rdi, %r11
    shrq    $1, %r11                /* r11 = n/2 two-element batches */
    testq   %r11, %r11
    jz      .Ltail
.Lpair:
    movq    (%rsi,%r8,8), %r9       /* v0 = data[i] */
    movq    8(%rsi,%r8,8), %r10     /* v1 = data[i+1] */
    incq    (%rcx,%r9,8)            /* ++hist[v0] */
    incq    (%rcx,%r10,8)           /* ++hist[v1]  (same bin is still correct) */
    addq    $2, %r8
    decq    %r11
    jne     .Lpair
.Ltail:
    testq   $1, %rdi                /* odd n -> one element left over */
    jz      .Ldone
    movq    (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
