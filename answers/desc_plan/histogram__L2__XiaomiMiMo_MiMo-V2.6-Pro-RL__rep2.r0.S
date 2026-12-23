/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *      rdi = n          (>= 1)
 *      rsi = data       (long * , n elements, values in [0, nbins-1])
 *      rdx = nbins      (>= 1)
 *      rcx = hist       (long * , nbins elements, output only)
 *
 * Phases implemented below:
 *   (a) no prologue work at all (no callee-saved registers are used),
 *   (b) zero hist[0 .. nbins-1]   -  AVX2 32-byte stores (4 longs) plus
 *                                   a scalar 8-byte tail for nbins & 3,
 *   (c) srcan data[0 .. n-1] and do hist[data[i]]++
 *       -  scalar update (AVX2 has gather but no scatter-add), unrolled 4x
 *          with the leftover n & 3 elements handled by a scalar tail,
 *   (d) vzeroupper + ret.
 *
 * Byte strides:  data elements are 8 bytes apart (32 bytes per 4-element
 * block), hist bins are 8 bytes apart (32 bytes per AVX2 zeroing chunk).
 * Relying on the contract 0 <= data[i] <= nbins-1, so every hist address
 * rcx + 8*data[i] is inside hist; data and hist do not overlap and data is
 * never written.  SIMD state is volatile in SysV, so nothing is saved.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ============ (b) zero hist[0 .. nbins-1] ============ */
        movq    %rdx, %r8               /* r8 = nbins                              */
        andq    $3, %r8                 /* r8 = nbins & 3  -> scalar tail count    */
        movq    %rdx, %r9
        subq    %r8, %r9                /* r9 = 4*q = nbins & ~3                   */
        leaq    (%rcx,%r9,8), %rax      /* rax = &hist[4*q] = tail start (bytes)   */
        shrq    $2, %r9                 /* r9 = q = nbins / 4                      */

        vpxor   %ymm0, %ymm0, %ymm0     /* 32 zero bytes                           */
        movq    %rcx, %r10              /* running pointer, stride 32 bytes        */

        testq   %r9, %r9
        jz      .Lz_tail
        .p2align 4
.Lz_loop:
        vmovdqu %ymm0, (%r10)           /* hist[4i .. 4i+3] = 0                    */
        addq    $32, %r10
        decq    %r9
        jnz     .Lz_loop

.Lz_tail:
        testq   %r8, %r8
        jz      .Lz_done
        .p2align 4
.Lz_tail_loop:
        movq    $0, (%rax)              /* one long (8 bytes) = 0                  */
        addq    $8, %rax                /* stride 8 bytes                          */
        decq    %r8
        jnz     .Lz_tail_loop

.Lz_done:
        /* rdi (n), rsi (data), rcx (hist) are still intact here. */

        /* ============ (c) count: hist[data[i]]++ ============ */
        movq    %rdi, %r11              /* r11 = n                                 */
        andq    $3, %rdi                /* rdi = n & 3 -> tail element count       */
        shrq    $2, %r11                /* r11 = number of 4-element blocks        */

        testq   %r11, %r11
        jz      .Lc_tail
        .p2align 4
.Lc_loop:
        movq    (%rsi), %rax            /* load the 4 elements first (8 bytes      */
        movq    8(%rsi), %r8            /* apart, 32 bytes per block) so the loads  */
        movq    16(%rsi), %r9           /* overlap the RMW chains                    */
        movq    24(%rsi), %r10
        addq    $32, %rsi
        incq    (%rcx,%rax,8)           /* hist[data[i+0]]++  (scale 8)            */
        incq    (%rcx,%r8,8)            /* hist[data[i+1]]++                       */
        incq    (%rcx,%r9,8)            /* hist[data[i+2]]++                       */
        incq    (%rcx,%r10,8)           /* hist[data[i+3]]++                       */
        decq    %r11
        jnz     .Lc_loop

.Lc_tail:
        testq   %rdi, %rdi
        jz      .Ldone
        .p2align 4
.Lc_tail_loop:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)           /* hist[data[i]]++                         */
        addq    $8, %rsi                /* stride 8 bytes                          */
        decq    %rdi
        jnz     .Lc_tail_loop

        /* ============ (d) done ============ */
.Ldone:
        vzeroupper
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
