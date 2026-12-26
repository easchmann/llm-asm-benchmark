/*
 * histogram — count occurrences of each value in data and store the
 * tally for value b in hist[b].
 *
 * C prototype:
 *     void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 calling convention:
 *     %rdi = n       number of elements in data  (>= 1)
 *     %rsi = data    pointer to n longs, every value in [0, nbins-1]
 *     %rdx = nbins   number of bins             (>= 1)
 *     %rcx = hist    pointer to nbins longs, contents undefined on entry,
 *                    does not overlap data
 *
 * Strategy:
 *   Pass 1: clear hist[0 .. nbins-1] using 32/16/8-byte SIMD stores.
 *   Pass 2: scalar read-modify-write loop (hist[v]++) since the scattered
 *           increments do not vectorize; unrolled 4x with the n%4 tail
 *           handled up front.
 *
 * Only caller-saved registers are used; no stack frame, no calls.
 * 64-bit increments, so bin counts cannot overflow for any valid n.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ------------------------------------------------------------
         * Pass 1: hist[0 .. nbins-1] = 0
         * ------------------------------------------------------------ */
        vpxor   %ymm0, %ymm0, %ymm0         /* 32-byte zero pattern          */
        movq    %rdx, %r8
        shlq    $3, %r8                     /* byte length = nbins * 8       */
        movq    %rcx, %r9                   /* running write pointer         */

.Lzero32:
        cmpq    $32, %r8
        jb      .Lzero16
        vmovdqu %ymm0, (%r9)
        addq    $32, %r9
        subq    $32, %r8
        jmp     .Lzero32

.Lzero16:                                   /* nbins*8 is always a multiple  */
        testq   $16, %r8                    /* of 8, so after the 32-byte    */
        jz      .Lzero8                     /* loop only 16- and 8-byte      */
        vmovdqu %xmm0, (%r9)                /* tails can remain.             */
        addq    $16, %r9

.Lzero8:
        testq   $8, %r8
        jz      .Lcount_prep
        movq    $0, (%r9)

        /* ------------------------------------------------------------
         * Pass 2: for every v in data, hist[v]++
         * ------------------------------------------------------------ */
.Lcount_prep:
        movq    %rdi, %r8
        andq    $3, %r8                     /* r8 = n % 4 (head remainder)   */
        jz      .Lgroups

        .p2align 4
.Lrem4:
        movq    (%rsi), %rax                /* v = data[i]                   */
        incq    (%rcx,%rax,8)               /* hist[v]++                     */
        addq    $8, %rsi
        decq    %r8
        jnz     .Lrem4

.Lgroups:
        shrq    $2, %rdi                    /* number of full 4-element runs */
        jz      .Ldone

        .p2align 4
.Lgrp4:
        movq    0(%rsi),  %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi),  %rax
        incq    (%rcx,%rax,8)
        movq    16(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    24(%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $32, %rsi
        decq    %rdi
        jnz     .Lgrp4

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
