/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   %rdi = n          (number of elements in data)
 *   %rsi = data       (pointer to n longs, values in [0, nbins-1])
 *   %rdx = nbins      (>= 1)
 *   %rcx = hist       (output, nbins longs, no overlap with data)
 *
 * GNU as, AT&T syntax, x86-64 System V, no other functions are called.
 * Uses SSE2/AVX (256-bit) only for clearing the histogram, then scalar integer code.
 */

        .text
        .globl  histogram
        .type   histogram, @function

        .p2align 4, 0x90
histogram:
        .cfi_startproc

        /* ---- special case nbins == 1 ---------------------------------- */
        /* 0 <= data[i] <= nbins-1 = 0  ==>  every element equals 0         */
        cmpq    $1, %rdx
        jne     .Linit
        movq    %rdi, (%rcx)            /* hist[0] = n                      */
        ret

.Linit:
        movq    %rcx, %r8               /* r8  = hist                       */
        movq    %rsi, %r9               /* r9  = data                       */
        movq    %rdi, %r10              /* r10 = n                          */

        /* ---- zero the histogram ---------------------------------------- */
        /* 8 longs (64 bytes) per iteration with two 256-bit stores          */
        movq    %r8, %rdi               /* rdi = running pointer            */
        movq    %rdx, %rsi              /* rsi = nbins                      */
        movq    %rsi, %rcx
        shrq    $3, %rcx                /* rcx = nbins >> 3                 */
        je      .Lzero_tail
        vpxor   %ymm0, %ymm0, %ymm0
        .p2align 4, 0x90
.Lzero_loop:
        vmovdqu %ymm0, (%rdi)
        vmovdqu %ymm0, 32(%rdi)
        addq    $64, %rdi
        decq    %rcx
        jne     .Lzero_loop

.Lzero_tail:
        andq    $7, %rsi                /* remaining 0..7 elements          */
        jz      .Lcount
        .p2align 4, 0x90
.Lzero_tail_loop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rsi
        jne     .Lzero_tail_loop

        /* ---- counting -------------------------------------------------- */
.Lcount:
        movq    %r10, %rcx              /* rcx = n                          */
        movq    %rcx, %rdx
        andq    $3, %rdx                /* peel: n & 3 elements             */
        jz      .Lmain
        .p2align 4, 0x90
.Lpeel:
        movq    (%r9), %rax
        incq    (%r8,%rax,8)
        addq    $8, %r9
        decq    %rdx
        jne     .Lpeel

        /* 4 elements per iteration: four loads + four independent RMWs,
           so the OoO engine can overlap the histogram updates              */
.Lmain:
        shrq    $2, %rcx                /* number of 4-element blocks       */
        jz      .Ldone
        .p2align 4, 0x90
.Lmain_loop:
        movq    (%r9), %rax
        movq    8(%r9), %rdx
        movq    16(%r9), %rsi
        movq    24(%r9), %r11
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rsi,8)
        incq    (%r8,%r11,8)
        addq    $32, %r9
        decq    %rcx
        jne     .Lmain_loop

.Ldone:
        vzeroupper
        ret

        .cfi_endproc
        .size   histogram, .-histogram

        .section        .note.GNU-stack,"",@progbits
