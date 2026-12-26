/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * SysV AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Pass 1 (SIMD): zero every element of hist[0 .. nbins-1].
 *   one YMM store writes  4 longs (32 bytes)
 *   one XMM store writes  2 longs (16 bytes)
 *   one MOVQ   store writes  1 long  ( 8 bytes)
 * Pass 2 (scalar, unrolled x4): hist[data[i]] += 1 for i = 0 .. n-1.
 *
 * Only caller-saved registers are used; no stack frame, no pushes.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ---------------- pass 1: zero hist ---------------- */
        movq    %rdx, %r8
        shrq    $2, %r8                 /* nbins / 4 : # of 32-byte chunks  */
        movq    %rdx, %r9
        andq    $3, %r9                 /* nbins % 4 : remaining longs      */
        movq    %rcx, %rdx              /* write ptr; rdi (n) stays intact  */
        vpxor   %ymm0, %ymm0, %ymm0     /* zero vector (AVX2)               */

        testq   %r8, %r8
        jz      .Lzero_pairs
        .p2align 4
.Lzero32:
        vmovdqu %ymm0, (%rdx)           /* 4 longs = 32 bytes               */
        addq    $32, %rdx
        decq    %r8
        jnz     .Lzero32

.Lzero_pairs:
        cmpq    $2, %r9
        jl      .Lzero_odd
        vmovdqu %xmm0, (%rdx)           /* 2 longs = 16 bytes               */
        addq    $16, %rdx
        subq    $2, %r9

.Lzero_odd:
        testq   %r9, %r9
        jz      .Lzero_done
        movq    $0, (%rdx)              /* final odd long (8 bytes)         */
.Lzero_done:

        /* ---------------- pass 2: count ------------------- */
        movq    %rdi, %r8
        shrq    $2, %r8                 /* n / 4 : full x4 iterations       */
        movq    %rdi, %r9
        andq    $3, %r9                 /* n % 4 : tail elements            */

        testq   %r8, %r8
        jz      .Ltail
        .p2align 4
.Lmain:
        movq    (%rsi),   %rax
        movq    8(%rsi),  %rdx
        movq    16(%rsi), %r10
        movq    24(%rsi), %r11
        incq    (%rcx,%rax,8)           /* hist[data[i+0]] += 1             */
        incq    (%rcx,%rdx,8)           /* hist[data[i+1]] += 1             */
        incq    (%rcx,%r10,8)           /* hist[data[i+2]] += 1             */
        incq    (%rcx,%r11,8)           /* hist[data[i+3]] += 1             */
        addq    $32, %rsi
        decq    %r8
        jnz     .Lmain

.Ltail:
        testq   %r9, %r9
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %r9
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section        .note.GNU-stack,"",@progbits
