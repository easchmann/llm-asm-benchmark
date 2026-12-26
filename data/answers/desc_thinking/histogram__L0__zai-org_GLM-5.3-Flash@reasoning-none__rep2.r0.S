/* call-id: 641583 */
/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 registers:
 *     %rdi = n      %rsi = data      %rdx = nbins      %rcx = hist
 *
 * Computes:
 *     for (b = 0; b < nbins; b++) hist[b] = 0;
 *     for (i = 0; i < n; i++)     hist[data[i]]++;
 *
 * Every long is 8 bytes.  data[i] is guaranteed to lie in [0, nbins-1],
 * so hist[data[i]] can be addressed directly as (%rcx, %value, 8) and
 * bumped with a plain (non-atomic) increment; duplicates within a group
 * are still handled correctly because each increment is its own
 * sequential read-modify-write.
 *
 * Only caller-saved registers (%rax, %r8-%r11, %xmm0) are used, so no
 * callee-saved state needs to be preserved and no stack frame is needed.
 */

    .text
    .globl  histogram
    .type   histogram, @function

    .p2align 4
histogram:
    /* ------------------------------------------------------------
     * Phase 1: zero hist[0 .. nbins-1]
     * Main loop zeroes 4 longs (32 bytes) per iteration using SSE2
     * unaligned stores; a scalar loop handles the 0..3 leftover
     * elements.  Handles nbins = 1 correctly as well.
     * ------------------------------------------------------------ */
    pxor    %xmm0, %xmm0              /* 16-byte zero vector */

    movq    %rdx, %r10                /* %r10 = nbins */
    shrq    $2, %r10                  /* number of full 4-long blocks */
    movq    %rcx, %r9                 /* %r9 = running pointer into hist */
    testq   %r10, %r10
    je      .Lzero_tail

    .p2align 4
.Lzero_vec:
    movdqu  %xmm0, 0(%r9)
    movdqu  %xmm0, 16(%r9)
    addq    $32, %r9
    decq    %r10
    jne     .Lzero_vec

.Lzero_tail:
    movq    %rdx, %rax
    andq    $3, %rax                  /* 0..3 trailing longs */
    jz      .Lzero_done

    .p2align 4
.Lzero_rem:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rax
    jne     .Lzero_rem

.Lzero_done:
    /* ------------------------------------------------------------
     * Phase 2: tally the histogram.
     * Main loop processes 4 data elements per iteration: all four
     * values are loaded first, then applied as scaled indices.
     * A scalar loop handles the 0..3 trailing elements.
     * %rdi (n) and %rcx (hist) are kept intact across the loops.
     * ------------------------------------------------------------ */
    movq    %rdi, %r10
    shrq    $2, %r10                  /* number of full 4-element groups */
    testq   %r10, %r10
    je      .Lcount_tail

    .p2align 4
.Lcount4:
    movq    0(%rsi),  %rax
    movq    8(%rsi),  %r8
    movq    16(%rsi), %r9
    movq    24(%rsi), %r11
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r11,8)
    addq    $32, %rsi
    decq    %r10
    jne     .Lcount4

.Lcount_tail:
    movq    %rdi, %r10
    andq    $3, %r10                  /* 0..3 trailing elements */
    jz      .Ldone

    .p2align 4
.Lcount1:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r10
    jne     .Lcount1

.Ldone:
    ret

    .size   histogram, .-histogram

    /* Mark stack as non-executable (avoids linker warnings). */
    .section .note.GNU-stack,"",@progbits
