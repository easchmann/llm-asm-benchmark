/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Zero hist[0..nbins-1] and then accumulate the counts.
 *  - hist is cleared with 32-byte AVX2 stores (with a scalar alignment
 *    peel and a scalar tail so nothing outside [hist, hist+nbins) is written).
 *  - data[] is scanned in 64-byte blocks; the inner loop is unrolled to
 *    amortise the loop overhead and to keep the store pipeline busy.
 *
 * Leaf function: no calls, no stack traffic, no callee-saved registers.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        movq    %rdi, %r8              /* r8  = n              */
        movq    %rdx, %r9              /* r9  = nbins          */
        movq    %rcx, %rdi             /* rdi = hist (cursor)  */
        movq    %rcx, %r11             /* r11 = hist (base)    */

        /* ----------------------------------------------------------------
         * zero the histogram
         * ---------------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0    /* broadcast zero vector */
        xorl    %eax, %eax             /* rax = 0 for rep stosq */

        /* scalar peel up to the next 32-byte boundary */
        movq    %rdi, %rcx
        andl    $31, %ecx
        jz      .Lzero_bulk            /* already 32-byte aligned */
        negq    %rcx
        andq    $24, %rcx              /* 8, 16 or 24 bytes to alignment */
        shrq    $3, %rcx               /* -> 1, 2 or 3 qwords             */
        cmpq    %r9, %rcx
        cmovaq  %r9, %rcx              /* never write past hist+nbins */
        subq    %rcx, %r9
        rep     stosq

        .p2align 4
.Lzero_bulk:
        cmpq    $16, %r9
        jb      .Lzero_vec_tail
.Lzero_bulk_loop:
        vmovdqa %ymm0,   0(%rdi)       /* 128 bytes of zeroes */
        vmovdqa %ymm0,  32(%rdi)
        vmovdqa %ymm0,  64(%rdi)
        vmovdqa %ymm0,  96(%rdi)
        addq    $128, %rdi
        subq    $16, %r9
        cmpq    $16, %r9
        jae     .Lzero_bulk_loop

.Lzero_vec_tail:
        cmpq    $4, %r9
        jb      .Lzero_scalar_tail
.Lzero_vec_tail_loop:
        vmovdqa %ymm0, (%rdi)          /* 32 bytes of zeroes */
        addq    $32, %rdi
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Lzero_vec_tail_loop

.Lzero_scalar_tail:
        testq   %r9, %r9
        jz      .Lzero_done
        movq    %r9, %rcx
        rep     stosq                  /* remaining 1..3 qwords */
.Lzero_done:

        /* ----------------------------------------------------------------
         * accumulate the counts
         * ---------------------------------------------------------------- */
        leaq    (%rsi,%r8,8), %r10     /* r10 = data end                    */
        cmpq    $8, %r8
        jb      .Lcount_tail           /* fewer than 8 values: scalar only */

        movq    %r10, %r9
        subq    $64, %r9               /* r9 = start of last full 64-byte block */

        .p2align 4
.Lcount_loop:
        movq     0(%rsi), %rax
        movq     8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %rdi
        incq    (%r11,%rax,8)
        incq    (%r11,%rcx,8)
        incq    (%r11,%rdx,8)
        incq    (%r11,%rdi,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rcx
        movq    48(%rsi), %rdx
        movq    56(%rsi), %rdi
        incq    (%r11,%rax,8)
        incq    (%r11,%rcx,8)
        incq    (%r11,%rdx,8)
        incq    (%r11,%rdi,8)

        addq    $64, %rsi
        cmpq    %r9, %rsi
        jbe     .Lcount_loop

.Lcount_tail:                          /* 0..7 leftover values */
        cmpq    %r10, %rsi
        jae     .Ldone
.Lcount_tail_loop:
        movq    (%rsi), %rax
        incq    (%r11,%rax,8)
        addq    $8, %rsi
        cmpq    %r10, %rsi
        jb      .Lcount_tail_loop

.Ldone:
        vzeroupper                     /* avoid AVX/SSE transition penalty */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
