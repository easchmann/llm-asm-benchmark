/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 * hist is output-only and its contents are undefined on entry, so we
 * first clear it (vectorized with AVX2), then count the occurrences.
 * Only caller-saved registers (and the caller-saved simd registers) are
 * used, so nothing has to be preserved on the stack.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ---------- 1. zero hist[0 .. nbins-1] ---------- */

        movq    %rcx, %r8               /* r8 = write pointer into hist */
        movq    %rdx, %r9               /* r9 = longs still to clear     */
        vpxor   %ymm0, %ymm0, %ymm0     /* 256 bits of zeros             */

        cmpq    $4, %r9
        jb      .Lzero_rem
        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%r8)            /* clear 4 longs (32 bytes)      */
        addq    $32, %r8
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Lzero_vec

.Lzero_rem:                             /* 0..3 leftover longs           */
        testq   %r9, %r9
        jz      .Lzero_done
.Lzero_one:
        movq    $0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     .Lzero_one
.Lzero_done:

        /* ---------- 2. hist[data[i]]++ for i = 0 .. n-1 ---------- */

        movq    %rdi, %r8               /* r8 = elements remaining       */
        movq    %rsi, %r9               /* r9 = running data pointer     */

        testq   %r8, %r8
        jz      .Ldone

        cmpq    $4, %r8
        jb      .Lcount_rem

        .p2align 4
.Lcount_loop:                           /* 4 elements per iteration      */
        movq    (%r9), %rax
        movq    8(%r9), %rdx
        movq    16(%r9), %r10
        movq    24(%r9), %r11
        addq    $32, %r9

        incq    (%rcx,%rax,8)           /* values are known to be in     */
        incq    (%rcx,%rdx,8)           /* [0, nbins-1] -> always a      */
        incq    (%rcx,%r10,8)           /* valid slot of hist            */
        incq    (%rcx,%r11,8)

        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lcount_loop

.Lcount_rem:                            /* 0..3 leftover elements        */
        testq   %r8, %r8
        jz      .Ldone
.Lcount_one:
        movq    (%r9), %rax
        addq    $8, %r9
        incq    (%rcx,%rax,8)
        decq    %r8
        jnz     .Lcount_one

.Ldone:
        vzeroupper                      /* keep legacy-SSE code in the   */
        ret                             /* caller fast                   */

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
