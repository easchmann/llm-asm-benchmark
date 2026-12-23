/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *     out[i] = a[0] + a[1] + ... + a[i]     for 0 <= i < n      (n >= 1)
 *
 * System V AMD64 ABI:
 *     n   -> rdi          (saved into the tail length, then destroyed)
 *     a   -> rsi          (advanced by the loops)
 *     out -> rdx          (advanced by the loops)
 *
 * Only caller-saved registers are used, so no stack frame is needed and no
 * callee-saved register has to be preserved.
 *
 * Algorithm:
 *   The running sum is kept as a 256-bit broadcast vector (ymm1).
 *   Every block of 8 longs is scanned with a vector prefix step on each
 *   4-element half (VPSLLDQ + VPADDQ + VPERMQ + VPBLENDD + VPADDQ), the
 *   total of the low half is added to the high half, then the carry is added
 *   to both halves and updated.  A scalar loop finishes the 0..7 leftover
 *   elements.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no AVX-512).
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 6
prefix_sum:
        vpxor   %ymm0, %ymm0, %ymm0             /* constant zero (for blends) */
        vpxor   %ymm1, %ymm1, %ymm1             /* broadcast of running carry = 0 */

        movq    %rdi, %rcx
        shrq    $3, %rcx                        /* number of 8-element blocks  */
        andq    $7, %rdi                        /* number of tail elements     */
        testq   %rcx, %rcx
        je      .Lblocks_done

        .p2align 4
.Lblocks:
        vmovdqu (%rsi), %ymm2                   /* x0 x1 x2 x3 */
        vmovdqu 32(%rsi), %ymm4                 /* x4 x5 x6 x7 */

        /* ---- inclusive scan of x0..x3 ------------------------------- */
        vpslldq  $8, %ymm2, %ymm3               /* [ 0,  x0,   0,  x2] */
        vpaddq   %ymm3, %ymm2, %ymm2            /* [x0, x0+x1, x2, x2+x3] */
        vpermq   $0x55, %ymm2, %ymm3            /* broadcast element 1 = x0+x1 */
        vpblendd $0x0F, %ymm0, %ymm3, %ymm3     /* zero the low 128 bits      */
        vpaddq   %ymm3, %ymm2, %ymm2            /* [x0, x0+x1, x0+x1+x2,
                                                    x0+x1+x2+x3]  (lane3 = T0) */

        /* ---- inclusive scan of x4..x7 ------------------------------- */
        vpslldq  $8, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm4, %ymm4
        vpermq   $0x55, %ymm4, %ymm5
        vpblendd $0x0F, %ymm0, %ymm5, %ymm5
        vpaddq   %ymm5, %ymm4, %ymm4            /* prefix of x4..x7 (lane3 = T1) */

        /* ---- propagate the partial total into the high half ---------- */
        vpermq   $0xFF, %ymm2, %ymm3            /* broadcast T0 = sum(x0..x3) */
        vpaddq   %ymm3, %ymm4, %ymm4            /* lane3 = T0+T1 = sum(x0..x7) */

        /* ---- finish the block ---------------------------------------- */
        vpermq   $0xFF, %ymm4, %ymm5            /* broadcast sum(x0..x7)       */
        vpaddq   %ymm1, %ymm2, %ymm2            /* out[0..3] += carry          */
        vpaddq   %ymm1, %ymm4, %ymm4            /* out[4..7] += carry          */
        vpaddq   %ymm5, %ymm1, %ymm1            /* carry   += sum(x0..x7)      */

        vmovdqu %ymm2, (%rdx)
        vmovdqu %ymm4, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lblocks

.Lblocks_done:
        /* ---- scalar tail: at most 7 elements ------------------------- */
        testq   %rdi, %rdi
        je      .Lfinish
        movq    %xmm1, %rax                     /* scalar running sum = carry  */

        .p2align 4
.Ltail:
        addq    (%rsi), %rax                    /* sum += a[i]                */
        movq    %rax, (%rdx)                    /* out[i] = sum               */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail

.Lfinish:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
