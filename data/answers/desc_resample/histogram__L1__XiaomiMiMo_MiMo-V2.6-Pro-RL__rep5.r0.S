/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n        (long)          number of data elements
 *   rsi = data     (const long *)  n elements, each in [0, nbins-1]
 *   rdx = nbins    (long)          number of histogram bins
 *   rcx = hist     (long *)        nbins elements, output only
 *
 * Only caller-saved registers are used, so no stack frame is required.
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        movq    %rcx, %r8              /* r8  = hist (base, stable)   */
        movq    %rdx, %r9              /* r9  = nbins                 */
        movq    %r8,  %rax             /* rax = write pointer         */

        vpxor   %ymm0, %ymm0, %ymm0    /* ymm0 = 256 zero bits        */

        /* ---------------------------------------------------------- */
        /* Phase 1: hist[0 .. nbins-1] = 0                            */
        /* ---------------------------------------------------------- */
        cmpq    $16, %r9
        jb      .Lz_tail8

        .p2align 4
.Lz_loop:
        vmovdqu %ymm0,    (%rax)        /* 4 * 32 = 128 bytes per iter */
        vmovdqu %ymm0,  32(%rax)
        vmovdqu %ymm0,  64(%rax)
        vmovdqu %ymm0,  96(%rax)
        addq    $128, %rax
        subq    $16,  %r9
        cmpq    $16,  %r9
        jae     .Lz_loop

.Lz_tail8:
        cmpq    $8,  %r9
        jb      .Lz_tail4
        vmovdqu %ymm0, (%rax)           /* 8 elements                  */
        addq    $32, %rax
        subq    $8,  %r9
.Lz_tail4:
        cmpq    $4,  %r9
        jb      .Lz_tail2
        vmovdqu %xmm0, (%rax)           /* 4 elements                  */
        addq    $16, %rax
        subq    $4,  %r9
.Lz_tail2:
        cmpq    $2,  %r9
        jb      .Lz_tail1
        vmovdqu %xmm0, (%rax)           /* 2 elements                  */
        addq    $16, %rax
        subq    $2,  %r9
.Lz_tail1:
        testq   %r9, %r9
        jz      .Lz_done
        movq    $0, (%rax)              /* 1 element                   */
.Lz_done:

        /* ---------------------------------------------------------- */
        /* Phase 2: hist[data[i]] += 1                                */
        /*                                                          */
        /* rdi = remaining n, rsi = moving data pointer, r8 = hist   */
        /* 8 data items per iteration; indices go into separate      */
        /* registers so all increments are independent and the       */
        /* out-of-order engine can overlap them.                     */
        /* ---------------------------------------------------------- */
        .p2align 4
.Lmain_loop:
        cmpq    $8, %rdi
        jb      .Ltail4

        movq    (%rsi),   %rax
        movq    8(%rsi),  %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %r9
        incq    (%r8,%rax,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%r9,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rcx
        movq    48(%rsi), %rdx
        movq    56(%rsi), %r9
        incq    (%r8,%rax,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%r9,8)

        addq    $64, %rsi
        subq    $8,  %rdi
        jmp     .Lmain_loop

        /* ---- tails: 4, 2, 1 elements ---- */
.Ltail4:
        cmpq    $4, %rdi
        jb      .Ltail2
        movq    (%rsi),   %rax
        movq    8(%rsi),  %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %r9
        incq    (%r8,%rax,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%r9,8)
        addq    $32, %rsi
        subq    $4,  %rdi
.Ltail2:
        cmpq    $2, %rdi
        jb      .Ltail1
        movq    (%rsi),  %rax
        movq    8(%rsi), %rcx
        incq    (%r8,%rax,8)
        incq    (%r8,%rcx,8)
        addq    $16, %rsi
        subq    $2,  %rdi
.Ltail1:
        testq   %rdi, %rdi
        jz      .Ldone
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
