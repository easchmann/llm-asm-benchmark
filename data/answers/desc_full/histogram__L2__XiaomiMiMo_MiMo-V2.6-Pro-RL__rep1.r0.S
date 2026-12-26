/*  void histogram(long n, const long *data, long nbins, long *hist);

    System V AMD64 ABI entry state
        rdi = n, rsi = data, rdx = nbins, rxc = hist   (rcx = hist)

    Plan
        1) hist[0 .. nbins-1] = 0        (8 bins at a time with AVX stores)
        2) hist[data[i]]++               (4 independent increments per pass)

    No callee-saved registers are touched and no calls are made.
*/

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* ---------- save the arguments that the zeroing code clobbers ---------- */
        movq    %rdi, %r8               /* r8  = n    */
        movq    %rsi, %r9               /* r9  = data */
        movq    %rcx, %r10              /* r10 = hist */

        /* ---------- hist[0 .. nbins-1] = 0 ---------- */
        movq    %r10, %rdi              /* write pointer               */
        vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0                    */
        movq    %rdx, %rcx              /* rcx = nbins                 */
        movq    %rcx, %rax
        andq    $-8, %rax               /* bins cleared 8 at a time    */
        je      .Lzero_tail

        .p2align 4
.Lzero_loop:
        vmovdqu %ymm0, (%rdi)           /* 4 bins */
        vmovdqu %ymm0, 32(%rdi)         /* 4 bins */
        addq    $64, %rdi
        subq    $8, %rax
        jne     .Lzero_loop

.Lzero_tail:
        andq    $7, %rcx                /* at most 7 bins remain */
        je      .Lzero_done
.Lzero_tloop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jne     .Lzero_tloop
.Lzero_done:

        /* ---------- hist[data[i]]++ ---------- */
        testq   %r8, %r8
        jle     .Ldone

        movq    %r8, %rcx
        andq    $3, %rcx                /* tail count (0..3)          */
        movq    %r8, %rdx
        andq    $-4, %rdx               /* main count (multiple of 4) */
        je      .Ltail

        .p2align 4
.Lloop4:
        movq    (%r9),   %rax
        movq    8(%r9),  %rsi
        movq    16(%r9), %rdi
        movq    24(%r9), %r11
        incq    (%r10, %rax, 8)         /* four independent RMWs let   */
        incq    (%r10, %rsi, 8)         /* several memory operations   */
        incq    (%r10, %rdi, 8)         /* be in flight at once        */
        incq    (%r10, %r11, 8)
        addq    $32, %r9
        subq    $4, %rdx
        jne     .Lloop4

.Ltail:
        testq   %rcx, %rcx
        je      .Ldone
.Lloop1:
        movq    (%r9), %rax
        incq    (%r10, %rax, 8)
        addq    $8, %r9
        decq    %rcx
        jne     .Lloop1

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
