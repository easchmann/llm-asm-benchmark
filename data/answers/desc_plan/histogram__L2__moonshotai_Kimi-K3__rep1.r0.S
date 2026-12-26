/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   %rdi = n        (>= 1)
 *   %rsi = data     (n longs, each value in [0, nbins-1])
 *   %rdx = nbins    (>= 1)
 *   %rcx = hist     (nbins longs, output only, undefined on entry)
 *
 * hist[b] = number of i in [0, n) with data[i] == b.
 *
 * Leaf function: uses only caller-saved registers, no stack frame,
 * no callee-saved registers touched.
 * Phase A zeroes hist with 256-bit AVX stores (scalar tail);
 * Phase B does a scalar read-modify-write count (AVX2 has no scatter,
 * and duplicate bin indices would collide in a vector RMW anyway).
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---------------- Phase A: zero hist[0 .. nbins-1] ---------------- */
    vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0 (VEX form clears upper 128 bits) */
    movq    %rdx, %r9
    shrq    $2, %r9                 /* r9 = nbins / 4 = # of 32-byte blocks */
    movq    %rcx, %r8               /* r8 = walking store pointer */
    testq   %r9, %r9
    jz      .Lzero_tail_setup       /* nbins < 4: skip vector loop */
    .p2align 4
.Lzero_loop:
    vmovdqu %ymm0, (%r8)            /* hist[4j .. 4j+3] = 0 (unaligned-safe) */
    addq    $32, %r8
    decq    %r9
    jnz     .Lzero_loop
.Lzero_tail_setup:
    andq    $3, %rdx                /* rdx = nbins % 4 leftover elements */
    jz      .Lcount_setup           /* multiple of 4: no tail */
.Lzero_tail:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lzero_tail
.Lcount_setup:
    /* ---------------- Phase B: count occurrences ---------------- */
    xorl    %r8d, %r8d              /* i = 0 */
    cmpq    %rdi, %r8
    jae     .Ldone                  /* n == 0 safety (n >= 1 per contract) */
    .p2align 4
.Lcount_loop:
    movq    (%rsi, %r8, 8), %rax    /* rax = data[i]; 0 <= rax <= nbins-1 */
    addq    $1, (%rcx, %rax, 8)     /* hist[rax] += 1 (in-bounds by contract) */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lcount_loop
.Ldone:
    vzeroupper                      /* avoid AVX->SSE transition penalty */
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
