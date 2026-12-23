# ---------------------------------------------------------------------------
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 (Linux) arguments:
#   rdi = n      (number of elements in data, >= 1)
#   rsi = data   (element i is guaranteed to be in [0, nbins-1])
#   rdx = nbins  (number of elements in hist, >= 1)
#   rcx = hist   (output only, initial contents undefined)
#
# Computation:
#   zero hist[0..nbins-1]
#   for i in 0..n-1:  hist[data[i]] += 1
#
# Zero fill uses AVX (32-/16-/8-byte stores); the counting loop uses plain
# 64-bit scalar read/modify/write, unrolled 4 elements per iteration.
# No other functions are called, no callee-saved registers are touched.
# ---------------------------------------------------------------------------

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* ---------------- zero hist (nbins * 8 bytes) ---------------- */
        vxorps  %ymm0, %ymm0, %ymm0      /* ymm0 = all zeros                */
        movq    %rcx, %r8                /* r8 = running store pointer      */
        movq    %rdx, %r9
        shlq    $3, %r9                  /* r9 = remaining bytes = nbins*8  */

.Lzero32:
        cmpq    $32, %r9
        jb      .Lzero_rest
        vmovdqu %ymm0, (%r8)             /* 32 bytes at a time              */
        addq    $32, %r8
        subq    $32, %r9
        jmp     .Lzero32

.Lzero_rest:                             /* 0, 8, 16 or 24 bytes remain     */
        cmpq    $16, %r9
        jb      .Lzero8
        vmovdqu %xmm0, (%r8)             /* 16 more bytes                   */
        addq    $16, %r8
        subq    $16, %r9
.Lzero8:
        cmpq    $8, %r9
        jb      .Lzero_done
        vmovq   %xmm0, (%r8)             /* exact final 8-byte store        */
.Lzero_done:

        /* ---------------- counting loop: 4 elements/iter ---------------- */
        .p2align 4
.Lmain4:
        cmpq    $4, %rdi
        jb      .Ltail

        movq    (%rsi),  %r10            /* data[i+0]                       */
        movq    8(%rsi), %r11            /* data[i+1]                       */
        incq    (%rcx,%r10,8)            /* hist[data[i+0]]++               */
        incq    (%rcx,%r11,8)            /* hist[data[i+1]]++               */
        movq    16(%rsi), %r10           /* data[i+2]                       */
        movq    24(%rsi), %r11           /* data[i+3]                       */
        incq    (%rcx,%r10,8)            /* hist[data[i+2]]++               */
        incq    (%rcx,%r11,8)            /* hist[data[i+3]]++               */

        addq    $32, %rsi
        subq    $4, %rdi
        jmp     .Lmain4

        /* ---------------- tail: 1..3 remaining elements ----------------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
.Ltail1:
        movq    (%rsi), %r10
        incq    (%rcx,%r10,8)
        addq    $8, %rsi
        decq    %rdi
        jne     .Ltail1
.Ldone:
        vzeroupper                       /* clean upper YMM state for caller */
        ret
        .size histogram, .-histogram
