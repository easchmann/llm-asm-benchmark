/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 args:  n = rdi, data = rsi, nbins = rdx, hist = rcx
 *
 * Phase A: zero hist[nbins] using SSE2 16-byte stores (2 longs per store)
 *          plus a scalar 8-byte tail for an odd nbins.
 * Phase B: scalar counting loop, increments [hist + data[i]*8].
 *
 * Only volatile registers are used: no callee-saves, no stack frame,
 * leaf function, no calls.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---- Phase A: zero the histogram ---- */

        pxor    %xmm0, %xmm0            /* xmm0 = zero vector           */
        movq    %rdx, %r11
        shlq    $3, %r11                /* r11 = nbins * 8 (byte length)*/
        movq    %rdx, %r9
        shrq    $1, %r9                 /* r9 = floor(nbins / 2) chunks */
        movq    %rcx, %r10              /* r10 = walking store pointer  */

        testq   %r9, %r9
        jz      .Lztail
.Lzh:
        movdqu  %xmm0, (%r10)           /* store 16 bytes = 2 longs     */
        addq    $16, %r10
        subq    $1, %r9
        jnz     .Lzh

.Lztail:
        /* If nbins is odd, one residual qword remains at
           hist + nbins*8 - 8.                                           */
        testb   $1, %dl
        jz      .Lzeroed
        movq    $0, -8(%rcx, %r11)      /* hist[nbins-1] = 0            */

.Lzeroed:
        /* ---- Phase B: counting loop ---- */

        /* r8 = data + n*8 : one-shot end pointer via scaled lea        */
        leaq    (%rsi, %rdi, 8), %r8

        /* do-while: n >= 1 is guaranteed by the contract, so the
           bottom-tested loop is safe and skips the entry test.         */
.Lcount:
        movq    (%rsi), %rax            /* rax = data[i]  (bin index d) */
        addq    $1, (%rcx, %rax, 8)     /* hist[d]++                    */
        addq    $8, %rsi                /* advance data pointer         */
        cmpq    %r8, %rsi
        jne     .Lcount

        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
