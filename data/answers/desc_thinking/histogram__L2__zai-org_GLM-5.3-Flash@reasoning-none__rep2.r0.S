/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n        (number of elements in data, >= 1)
 *   rsi = data     (n signed 64-bit values, each guaranteed in [0, nbins-1])
 *   rdx = nbins    (number of output bins, >= 1)
 *   rcx = hist     (nbins 64-bit counters, output only, initially undefined)
 *
 * Computes: hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
 *
 * Implementation notes:
 *   - Phase 1 zeroes hist: full groups of 4 longs (32 bytes) are stored with
 *     two SSE2 movdqu stores; the tail of 0..3 longs is stored with plain
 *     8-byte stores, so no store ever writes past the end of the
 *     nbins*8-byte output buffer.
 *   - Phase 2 increments hist[data[i]].  The store address depends on the
 *     loaded value (a scatter update); without AVX-512 scatter this cannot
 *     be vectorized, so it is a scalar read-modify-write loop, unrolled
 *     4x, followed by a scalar tail.
 *   - Only caller-saved registers are used: no callee-saved spills and no
 *     stack frame.  No calls, no AVX/AVX-512, no particular sizes assumed.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:
        /* Keep the hist base pointer in r9; rcx is used as a scratch cursor. */
        movq    %rcx, %r9

        /* ================== phase 1: zero hist[0 .. nbins) ================== */
        pxor    %xmm0, %xmm0            /* 16 zero bytes */
        movq    %rdx, %r11              /* r11 = longs left to zero  */
        shrq    $2, %r11                /* groups of 4 longs (32 bytes) */
        testq   %r11, %r11
        jz      .Lzero_tail
.Lzero_group:
        movdqu  %xmm0, 0(%rcx)
        movdqu  %xmm0, 16(%rcx)
        addq    $32, %rcx
        subq    $1, %r11
        jne     .Lzero_group
.Lzero_tail:
        movq    %rdx, %r8
        andl    $3, %r8d                /* remaining longs (0..3) */
        jz      .Lzero_done
.Lzero_tl:
        movq    $0, (%rcx)
        addq    $8, %rcx
        subl    $1, %r8d
        jne     .Lzero_tl
.Lzero_done:

        /* ================= phase 2: hist[data[i]]++ for all i ================ */
        movq    %rdi, %r8               /* r8 = elements left */
        testq   %r8, %r8
        jz      .Ldone
        cmpq    $4, %r8
        jb      .Lcount_scalar
        .p2align 4
.Lcount4:
        movq    0(%rsi), %rax
        movq    8(%rsi), %rdx
        movq    16(%rsi), %r10
        movq    24(%rsi), %r11
        incq    (%r9,%rax,8)
        incq    (%r9,%rdx,8)
        incq    (%r9,%r10,8)
        incq    (%r9,%r11,8)
        addq    $32, %rsi
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lcount4
.Lcount_scalar:
        testq   %r8, %r8
        jz      .Ldone
.Lcount1:
        movq    (%rsi), %rax
        incq    (%r9,%rax,8)
        addq    $8, %rsi
        subq    $1, %r8
        jne     .Lcount1
.Ldone:
        ret
        .size   histogram, .-histogram
