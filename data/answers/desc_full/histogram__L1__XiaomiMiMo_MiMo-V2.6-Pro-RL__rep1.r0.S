/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n      (> 0)          number of samples
 *   rsi = data   (n longs)      each element in [0, nbins-1]
 *   rdx = nbins  (> 0)          number of bins
 *   rcx = hist   (nbins longs)  output only, does not overlap data
 *
 * Semantics:
 *   for (i = 0; i < nbins; i++) hist[i] = 0;
 *   for (i = 0; i < n; i++)     hist[data[i]]++;
 *
 * Only baseline SSE2 is used for the vectorized clearing (works on every
 * x86-64 CPU), the accumulation is done with an unrolled scalar loop that
 * keeps the load / add / store pairs independent of each other.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 6
histogram:
        .cfi_startproc

        /* -----------------------------------------------------------------
         * Phase 1 -- clear the histogram:  hist[i] = 0, 0 <= i < nbins
         *
         *   r8 = running pointer into hist  (starts at hist)
         *   r9 = remaining number of bins
         *   xmm0 = all-zero vector
         * Clear 128 bytes (16 bins) at a time, then 16 bytes at a time,
         * then the last single bin if nbins is odd.
         * ----------------------------------------------------------------- */
        pxor    %xmm0, %xmm0
        movq    %rcx, %r8
        movq    %rdx, %r9

        cmpq    $16, %r9
        jb      .Lzero16_done

.Lzero16:
        movdqu  %xmm0,    0(%r8)
        movdqu  %xmm0,   16(%r8)
        movdqu  %xmm0,   32(%r8)
        movdqu  %xmm0,   48(%r8)
        movdqu  %xmm0,   64(%r8)
        movdqu  %xmm0,   80(%r8)
        movdqu  %xmm0,   96(%r8)
        movdqu  %xmm0,  112(%r8)
        addq    $128, %r8
        subq    $16, %r9
        cmpq    $16, %r9
        jae     .Lzero16

.Lzero16_done:
        cmpq    $2, %r9
        jb      .Lzero1_done

.Lzero2:                        /* 2 bins (16 bytes) per iteration */
        movdqu  %xmm0, (%r8)
        addq    $16, %r8
        subq    $2, %r9
        cmpq    $2, %r9
        jae     .Lzero2

.Lzero1_done:
        testq   %r9, %r9        /* one bin left iff nbins is odd */
        jz      .Laccumulate
        movq    $0, (%r8)

        /* -----------------------------------------------------------------
         * Phase 2 -- accumulate:  hist[data[i]]++
         *
         * Processes 8 samples per iteration; the 8 increments are
         * independent, so the out-of-order engine can overlap them.
         * ----------------------------------------------------------------- */
.Laccumulate:
        testq   %rdi, %rdi
        jz      .Ldone          /* n >= 1 by contract, kept for safety */

        cmpq    $8, %rdi
        jb      .Ltail

        .p2align 4
.Lloop8:
        movq      0(%rsi), %r8
        movq      8(%rsi), %r9
        movq     16(%rsi), %r10
        movq     24(%rsi), %r11
        incq      (%rcx, %r8,  8)
        incq      (%rcx, %r9,  8)
        incq      (%rcx, %r10, 8)
        incq      (%rcx, %r11, 8)

        movq     32(%rsi), %r8
        movq     40(%rsi), %r9
        movq     48(%rsi), %r10
        movq     56(%rsi), %r11
        incq      (%rcx, %r8,  8)
        incq      (%rcx, %r9,  8)
        incq      (%rcx, %r10, 8)
        incq      (%rcx, %r11, 8)

        addq     $64, %rsi
        subq     $8, %rdi
        cmpq     $8, %rdi
        jae      .Lloop8

.Ltail:                         /* 0 .. 7 samples left */
        testq   %rdi, %rdi
        jz      .Ldone

.Lloop1:
        movq     (%rsi), %r8
        incq     (%rcx, %r8, 8)
        addq     $8, %rsi
        decq     %rdi
        jnz      .Lloop1

.Ldone:
        ret
        .cfi_endproc
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
