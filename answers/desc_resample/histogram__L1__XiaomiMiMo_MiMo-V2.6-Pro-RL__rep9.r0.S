/*
 * histogram.S -- x86-64 (System V) histogram builder
 *
 *   void histogram(long n, const long *data, long nbins, long *hist);
 *
 * On entry:
 *   rdi = n      (>= 1)
 *   rsi = data   (n longs, every element in [0, nbins-1])
 *   rdx = nbins  (>= 1)
 *   rcx = hist   (nbins longs, output only, does not overlap data)
 *
 * Calls nothing, saves no callee-saved register, uses only
 * SSE2/AVX/AVX2 (no AVX-512).  Total work: O(n + nbins).
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* ===========================================================
         * Fast paths for the degenerate sizes nbins == 1 and nbins == 2
         * =========================================================== */
        cmpq    $1, %rdx
        je      .Lnbins1                /* everything belongs to hist[0] */

        cmpq    $2, %rdx
        je      .Lnbins2                /* data[] then holds only 0 and 1 */

        /* ===========================================================
         * 1) hist[0 .. nbins-1] = 0     (32-byte AVX2 stores where possible)
         * =========================================================== */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8               /* longs still to clear          */
        movq    %rcx, %r9               /* destination cursor            */

        cmpq    $4, %r8
        jb      .Lzero_tail

.Lzero_ymm:
        vmovdqu %ymm0, (%r9)            /* clear 4 longs (32 bytes)      */
        addq    $32, %r9
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lzero_ymm

.Lzero_tail:
        cmpq    $2, %r8
        jb      .Lzero_last
        vmovdqu %xmm0, (%r9)            /* clear 2 longs (16 bytes)      */
        addq    $16, %r9
        subq    $2, %r8

.Lzero_last:
        testq   %r8, %r8
        jz      .Lzero_done
        movq    $0, (%r9)               /* clear 1 long (8 bytes)        */
.Lzero_done:
        vzeroupper                      /* leave clean vector state      */

        /* ===========================================================
         * 2) hist[data[i]] += 1,  8 elements per loop body to amortise
         *    the loop overhead
         * =========================================================== */
        movq    %rdi, %r8
        andq    $7, %r8                 /* tail elements  = n & 7        */
        shrq    $3, %rdi                /* main blocks    = n >> 3       */
        jz      .Lcount_tail

        .p2align 4
.Lcount_main:
        movq      (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq     8(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    16(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    24(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    32(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    40(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    48(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        movq    56(%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $64, %rsi
        decq    %rdi
        jnz     .Lcount_main

.Lcount_tail:
        testq   %r8, %r8
        jz      .Lcount_done

.Lcount_tail_loop:
        movq      (%rsi), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %r8
        jnz     .Lcount_tail_loop

.Lcount_done:
        ret

        /* ===========================================================
         * nbins == 1 : one single counter, hist[0] = n
         * =========================================================== */
.Lnbins1:
        movq    %rdi, (%rcx)
        ret

        /* ===========================================================
         * nbins == 2 : data[] contains only 0 and 1, therefore the number
         *              of ones is just the sum of the elements and the
         *              number of zeros is n - that sum.
         * =========================================================== */
.Lnbins2:
        movq    %rdi, %r9               /* keep n                        */
        xorq    %rax, %rax              /* ones                          */
        movq    %rdi, %r8
        andq    $7, %r8
        shrq    $3, %rdi
        jz      .Lcnt2_tail

        .p2align 4
.Lcnt2_main:
        addq      (%rsi), %rax
        addq     8(%rsi), %rax
        addq    16(%rsi), %rax
        addq    24(%rsi), %rax
        addq    32(%rsi), %rax
        addq    40(%rsi), %rax
        addq    48(%rsi), %rax
        addq    56(%rsi), %rax
        addq    $64, %rsi
        decq    %rdi
        jnz     .Lcnt2_main

.Lcnt2_tail:
        testq   %r8, %r8
        jz      .Lcnt2_done

.Lcnt2_tail_loop:
        addq    (%rsi), %rax
        addq    $8, %rsi
        decq    %r8
        jnz     .Lcnt2_tail_loop

.Lcnt2_done:
        subq    %rax, %r9               /* zeros = n - ones              */
        movq    %r9, (%rcx)             /* hist[0]                       */
        movq    %rax, 8(%rcx)           /* hist[1]                       */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
