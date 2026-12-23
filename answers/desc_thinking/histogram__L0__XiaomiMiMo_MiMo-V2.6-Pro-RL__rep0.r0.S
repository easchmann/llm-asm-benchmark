/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   %rdi = n      (number of elements in data)
 *   %rsi = data   (pointer to n longs)
 *   %rdx = nbins  (number of histogram bins)
 *   %rcx = hist   (pointer to nbins longs, output only)
 *
 * Algorithm: clear all bins to zero, then hist[data[i]]++ for every i.
 *
 * Implementation notes:
 *   - The bin-clearing loop stores 64 bytes per iteration with four
 *     128-bit SSE2 stores (unaligned form, so no alignment requirement),
 *     with a small scalar tail for the last 0..7 bins.
 *   - The accumulation loop is unrolled 8x.  The eight loads are issued
 *     first and the eight increments follow, so the machine always has
 *     eight independent address chains in flight; this hides "incq (mem)"
 *     latency and, more importantly, let work inside one batch proceed
 *     while an earlier update to the *same* bin drains through the store
 *     buffer (store-to-load forwarding).
 *   - Only the base x86-64 ISA (incl. SSE2, which is mandatory in 64-bit
 *     mode) is used, and the routine is a strict leaf function: it calls
 *     nothing and uses no stack frame beyond the two callee-saved
 *     registers it needs.  DF is assumed clear, as required by the ABI.
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        pushq   %r12
        pushq   %r13

        movq    %rcx, %r9               /* %r9  = hist (base for all updates) */
        movq    %rdi, %r8               /* %r8  = n (elements left)           */

        /* ---------------- 1. clear the histogram ---------------- */

        movq    %rdx, %rdi              /* %rdi = bins left to clear          */
        movq    %r9,  %r10              /* %r10 = write pointer               */
        xorl    %eax, %eax              /* %rax = 0 (scalar store filler)     */
        pxor    %xmm0, %xmm0            /* %xmm0 = 0 (vector store filler)    */

        cmpq    $8, %rdi
        jb      .Lzero_tail

        .p2align 4
.Lzero_loop:                            /* clear 8 bins (64 bytes) per pass   */
        movdqu  %xmm0, (%r10)
        movdqu  %xmm0, 16(%r10)
        movdqu  %xmm0, 32(%r10)
        movdqu  %xmm0, 48(%r10)
        addq    $64, %r10
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lzero_loop

.Lzero_tail:                            /* clear the last 0..7 bins           */
        testq   %rdi, %rdi
        jz      .Lzero_done
.Lzero_tail_loop:
        movq    %rax, (%r10)            /* %rax == 0                          */
        addq    $8, %r10
        decq    %rdi
        jnz     .Lzero_tail_loop

.Lzero_done:

        /* ---------------- 2. accumulate the histogram ----------- */

        testq   %r8, %r8
        jle     .Ldone
        cmpq    $8, %r8
        jb      .Ltail

        .p2align 4
.Lloop:
        movq     (%rsi),  %rax          /* load 8 values                      */
        movq     8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %rdi
        movq    32(%rsi), %r10
        movq    40(%rsi), %r11
        movq    48(%rsi), %r12
        movq    56(%rsi), %r13

        incq    (%r9,%rax,8)            /* hist[value]++ for each of the 8    */
        incq    (%r9,%rcx,8)
        incq    (%r9,%rdx,8)
        incq    (%r9,%rdi,8)
        incq    (%r9,%r10,8)
        incq    (%r9,%r11,8)
        incq    (%r9,%r12,8)
        incq    (%r9,%r13,8)

        addq    $64, %rsi
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lloop

.Ltail:                                 /* up to 7 remaining elements         */
        testq   %r8, %r8
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%r9,%rax,8)
        addq    $8, %rsi
        decq    %r8
        jnz     .Ltail_loop

.Ldone:
        popq    %r13
        popq    %r12
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
