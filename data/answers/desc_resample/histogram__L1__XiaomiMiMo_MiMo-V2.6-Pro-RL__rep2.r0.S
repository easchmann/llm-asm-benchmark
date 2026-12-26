/*  histogram.S
 *
 *  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 calling convention:
 *      rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 *  All data[] values are guaranteed to be in [0, nbins-1], hist[] is
 *  output-only, the two arrays do not overlap.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        .cfi_startproc
        .byte   0xf3,0x0f,0x1e,0xfa        /* endbr64 */

        /* r8 = hist base pointer (kept for the whole function) */
        movq    %rcx, %r8

        /* ---------------------------------------------------------
           1) Clear hist[0 .. nbins-1]
           --------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0        /* ymm0 = 0 */
        movq    %rdx, %r9                  /* r9 = remaining bins */
        cmpq    $4, %r9
        jb      .Lzero_tail

        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%rcx)              /* 4 longs at a time */
        addq    $32, %rcx
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Lzero_vec

.Lzero_tail:
        testq   %r9, %r9
        jz      .Lzero_done
.Lzero_tail_loop:
        movq    $0, (%rcx)
        addq    $8, %rcx
        decq    %r9
        jnz     .Lzero_tail_loop
.Lzero_done:

        /* ---------------------------------------------------------
           2) hist[data[i]]++
           --------------------------------------------------------- */
        movq    %rdi, %r9                  /* r9 = elements left */
        testq   %r9, %r9
        jz      .Ldone
        cmpq    $4, %r9
        jb      .Lcnt_tail

        .p2align 4
.Lcnt_loop:
        movq    (%rsi),     %rax
        movq    8(%rsi),    %rdx
        movq    16(%rsi),   %rcx
        movq    24(%rsi),   %r10
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%r10,8)
        addq    $32, %rsi
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Lcnt_loop

.Lcnt_tail:
        testq   %r9, %r9
        jz      .Ldone
.Lcnt_tail_loop:
        movq    (%rsi), %rax
        addq    $8, %rsi
        incq    (%r8,%rax,8)
        decq    %r9
        jnz     .Lcnt_tail_loop

.Ldone:
        vzeroupper                         /* avoid AVX/SSE transition penalty */
        ret
        .cfi_endproc
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
