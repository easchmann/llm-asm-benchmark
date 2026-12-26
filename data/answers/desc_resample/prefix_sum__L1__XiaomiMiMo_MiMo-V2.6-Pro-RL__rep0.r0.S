/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   rdi = n   (>= 1)
 *   rsi = a
 *   rdx = out
 *
 * Inclusive (running) prefix sum:
 *      s = 0;
 *      for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * StringBuilder: AVX2, no AVX-512, no calls to other functions.
 */

    .text

/* ------------------------------------------------------------------
 * PREFIX4 src, dst, t1, t2
 *   Computes the inclusive prefix sum of the four int64 values kept in
 *   the ymm register `src` and leaves the result in `dst`:
 *       dst = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *   t1/t2 are scratch registers.
 *
 *   y = x + swap_qwords(x)          -> [x0+x1, x0+x1, x2+x3, x2+x3]
 *   seg = unpack_low(x, y)          -> [x0, y0, x2, y2]
 *   t1 = [0,0,y0,y0]                -> (vperm2i128 with the low half zeroed)
 *   dst = seg + t1
 * ------------------------------------------------------------------ */
    .macro  PREFIX4 src, dst, t1, t2
        vpermq      $0xB1, \src, \t1
        vpaddq      \src, \t1, \t1
        vpunpcklqdq \t1, \src, \t2
        vperm2i128  $0x08, \t1, \t1, \t1
        vpaddq      \t1, \t2, \dst
    .endm


    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:

    xorq    %r10, %r10                 /* scalar accumulator (tail / small n)  */

    cmpq    $16, %rdi
    jl      .Lscalar                   /* too small for the vector loop        */

    vpxor   %ymm12, %ymm12, %ymm12     /* carry-in, kept as a 4x broadcast     */

    .p2align 4
.Lloop:
    /* ---- load 16 elements ------------------------------------------ */
    vmovdqu     (%rsi),      %ymm0
    vmovdqu     32(%rsi),    %ymm1
    vmovdqu     64(%rsi),    %ymm2
    vmovdqu     96(%rsi),    %ymm3

    /* ---- sum of the 16 elements, reduced into every lane ------------ */
    vpaddq      %ymm1, %ymm0, %ymm8
    vpaddq      %ymm3, %ymm2, %ymm9
    vpaddq      %ymm9, %ymm8, %ymm8            /* lane sums              */
    vpermq      $0xB1, %ymm8, %ymm9
    vpaddq      %ymm9, %ymm8, %ymm8            /* 128-bit-lane pair sums */
    vperm2i128  $0x21, %ymm8, %ymm8, %ymm9
    vpaddq      %ymm9, %ymm8, %ymm14           /* total, in all lanes    */

    /* ---- local prefixes of the four 4-element groups ---------------- */
    PREFIX4 %ymm0, %ymm4, %ymm8, %ymm9
    PREFIX4 %ymm1, %ymm5, %ymm8, %ymm9
    PREFIX4 %ymm2, %ymm6, %ymm8, %ymm9
    PREFIX4 %ymm3, %ymm7, %ymm8, %ymm9

    /* ---- offsets from the groups that precede each one -------------- */
    vpermq      $0xFF, %ymm4, %ymm8            /* broadcast sum(v0)      */
    vpaddq      %ymm12, %ymm8, %ymm9           /* C + sum(v0)            */
    vpermq      $0xFF, %ymm5, %ymm10           /* broadcast sum(v1)      */
    vpaddq      %ymm9, %ymm10, %ymm10          /* C + sum(v0) + sum(v1)  */
    vpermq      $0xFF, %ymm6, %ymm11           /* broadcast sum(v2)      */
    vpaddq      %ymm10, %ymm11, %ymm11         /* C + sum(v0..v2)        */

    /* ---- store the 16 results -------------------------------------- */
    vpaddq      %ymm12, %ymm4, %ymm0
    vmovdqu     %ymm0, (%rdx)
    vpaddq      %ymm9,  %ymm5, %ymm1
    vmovdqu     %ymm1, 32(%rdx)
    vpaddq      %ymm10, %ymm6, %ymm2
    vmovdqu     %ymm2, 64(%rdx)
    vpaddq      %ymm11, %ymm7, %ymm3
    vmovdqu     %ymm3, 96(%rdx)

    /* ---- carry = carry + sum of this block -------------------------- */
    vpaddq      %ymm14, %ymm12, %ymm12

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jge     .Lloop

    vmovq   %xmm12, %r10                /* move the carry back to a GPR  */

    /* ---- scalar tail (also the entry path when n < 16) -------------- */
.Lscalar:
    testq   %rdi, %rdi
    jle     .Ldone

.Lscalar_loop:
    addq    (%rsi), %r10
    movq    %r10, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
