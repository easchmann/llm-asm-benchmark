/*
 *  void sort8(long n, long *a);
 *
 *  System V AMD64:  rdi = n (positive multiple of 8),  rsi = a
 *
 *  Every block of 8 consecutive longs is sorted in place by an AVX2 bitonic
 *  sorting network running on the two ymm registers that hold the block:
 *
 *      ymm0 = [x0 x1 x2 x3]              ymm1 = [x4 x5 x6 x7]
 *
 *    1) sort x0..x3 and x4..x7            (two 4-element sorting networks)
 *    2) ymm1 <- vpermq(ymm1, reverse)  -> [x7 x6 x5 x4]
 *       the 8 values now form the bitonic sequence (ascending | descending)
 *    3) compare-exchange every lane of ymm0 with the corresponding lane of
 *       ymm1: minima stay in ymm0, maxima move to ymm1
 *    4) bitonic merge of both 4-lane halves -> both halves sorted
 *
 *  Compare-exchange of lanes p and q (p < q) inside a register R:
 *
 *      S = vpermq(R)        lanes p and q exchanged   (S[p]=R[q], S[q]=R[p])
 *      M = vpcmpgtq R, S    signed (R > S) per lane
 *      M = vpermq(M)        lanes p and q now hold the *same* mask,
 *                           equal to "R[p] > R[q]"
 *      R = vpblendvb M, S, R   lane: mask bit set ? S : R
 *                           => lane p = min, lane q = max
 *
 *  AT&T operand order of vpblendvb is:
 *      vpblendvb <mask>, <selected when mask bit = 1>, <selected when 0>, <dst>
 *
 *  ymm2 = permuted copy, ymm3 = mask, ymm4 = scratch.  All registers used
 *  are caller saved, so no stack frame and no saves are needed.
 */

    .text
    .p2align  4
    .globl    sort8
    .type     sort8, @function

sort8:
    test      %rdi, %rdi
    je        .Ldone

    .p2align  4
.Lloop:
    vmovdqu   (%rsi),   %ymm0            /* x0 x1 x2 x3 */
    vmovdqu   32(%rsi), %ymm1            /* x4 x5 x6 x7 */

    /* ---------------- sort x0..x3 : (0,1) (2,3) (0,2) (1,3) (1,2) ---------------- */

    /* (0,1) */
    vpermq    $0xe1, %ymm0, %ymm2        /* S = [x1 x0 x2 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3        /* M = (ymm0 > S) per lane */
    vpermq    $0xe0, %ymm3, %ymm3        /* lane0 = lane1 = (x0 > x1) */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0 /* min -> lane0, max -> lane1 */

    /* (2,3) */
    vpermq    $0xb4, %ymm0, %ymm2        /* S = [x0 x1 x3 x2] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3        /* lane2 = lane3 = (x2 > x3) */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (0,2) */
    vpermq    $0xc6, %ymm0, %ymm2        /* S = [x2 x1 x0 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3        /* lane0 = lane2 = (x0 > x2) */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (1,3) */
    vpermq    $0x6c, %ymm0, %ymm2        /* S = [x0 x3 x2 x1] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0x64, %ymm3, %ymm3        /* lane1 = lane3 = (x1 > x3) */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (1,2) */
    vpermq    $0xd8, %ymm0, %ymm2        /* S = [x0 x2 x1 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xd4, %ymm3, %ymm3        /* lane1 = lane2 = (x1 > x2) */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* ---------------- sort x4..x7 : same network on ymm1 ---------------- */

    /* (0,1) */
    vpermq    $0xe1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (2,3) */
    vpermq    $0xb4, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (0,2) */
    vpermq    $0xc6, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (1,3) */
    vpermq    $0x6c, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (1,2) */
    vpermq    $0xd8, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xd4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* ---------------- bitonic merge of the 8 values ---------------- */

    vpermq    $0x1b, %ymm1, %ymm1        /* ymm1 = [x7 x6 x5 x4]  (asc | desc) */

    vpcmpgtq  %ymm1, %ymm0, %ymm2        /* per lane: ymm0 > ymm1 ? */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4 /* ymm4 = maxima */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0 /* ymm0 = minima */
    vmovdqa   %ymm4, %ymm1               /* ymm1 = maxima */

    /* ---------------- merge ymm0 half : (0,2) (1,3) (0,1) (2,3) ---------------- */

    /* (0,2) */
    vpermq    $0xc6, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (1,3) */
    vpermq    $0x6c, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (0,1) */
    vpermq    $0xe1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* (2,3) */
    vpermq    $0xb4, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

    /* ---------------- merge ymm1 half : (0,2) (1,3) (0,1) (2,3) ---------------- */

    /* (0,2) */
    vpermq    $0xc6, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (1,3) */
    vpermq    $0x6c, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (0,1) */
    vpermq    $0xe1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* (2,3) */
    vpermq    $0xb4, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    /* store the sorted block and advance to the next one */
    vmovdqu   %ymm0, (%rsi)
    vmovdqu   %ymm1, 32(%rsi)

    addq      $64, %rsi
    subq      $8, %rdi
    jnz       .Lloop

.Ldone:
    vzeroupper
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
