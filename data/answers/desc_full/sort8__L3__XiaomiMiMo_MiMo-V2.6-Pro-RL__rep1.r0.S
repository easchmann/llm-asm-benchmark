/*
 * void sort8(long n, long *a);
 *   System V: rdi = n (positive multiple of 8), rsi = a
 *
 * Every block of 8 consecutive 64-bit elements is sorted in place with an
 * AVX2 bitonic network executed on the two ymm registers holding the block:
 *
 *   ymm0 = [x0 x1 x2 x3]   (a[0..3] of the block)
 *   ymm1 = [x4 x5 x6 x7]   (a[4..7] of the block)
 *
 *   1) sort x0..x3 and x4..x7                (5+5 comparators)
 *   2) reverse ymm1  ->  ascending | descending  (a bitonic sequence)
 *   3) compare-exchange (x0,x4) (x1,x5) (x2,x6) (x3,x7)   (all at once)
 *   4) bitonic-merge each resulting 4-element half      (4+4 comparators)
 *
 * A comparator (p,q), p<q, inside one 256-bit register R (4 lanes) is:
 *     S = vpermq(R) with lanes p and q swapped
 *     M = sign(R > S), duplicated into lanes p and q
 *     R = M ? S : R        (min -> lane p, max -> lane q)
 *
 * Scratch: ymm2, ymm3, ymm4 (all caller saved).
 */

    .text
    .p2align 4
    .globl  sort8
    .type   sort8, @function

sort8:
    test    %rdi, %rdi
    je      .Ldone

.Lloop:
    vmovdqu (%rsi),   %ymm0          /* x0 x1 x2 x3 */
    vmovdqu 32(%rsi), %ymm1          /* x4 x5 x6 x7 */

    /* ---------------- sort x0..x3 ---------------- */
    /* (0,1) */
    vpermq    $0xe1, %ymm0, %ymm2    /* [x1 x0 x2 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3    /* lane0 = lane1 = (x0 > x1) */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (2,3) */
    vpermq    $0xb4, %ymm0, %ymm2    /* [x0 x1 x3 x2] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3    /* lane2 = lane3 = (x2 > x3) */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (0,2) */
    vpermq    $0xc6, %ymm0, %ymm2    /* [x2 x1 x0 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3    /* lane0 = lane2 = (x0 > x2) */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (1,3) */
    vpermq    $0x6c, %ymm0, %ymm2    /* [x0 x3 x2 x1] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0x64, %ymm3, %ymm3    /* lane1 = lane3 = (x1 > x3) */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (1,2) */
    vpermq    $0xd8, %ymm0, %ymm2    /* [x0 x2 x1 x3] */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xd4, %ymm3, %ymm3    /* lane1 = lane2 = (x1 > x2) */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* ---------------- sort x4..x7 ---------------- */
    /* (0,1) */
    vpermq    $0xe1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (2,3) */
    vpermq    $0xb4, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (0,2) */
    vpermq    $0xc6, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (1,3) */
    vpermq    $0x6c, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (1,2) */
    vpermq    $0xd8, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xd4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* ---- compare-exchange (x0,x4) (x1,x5) (x2,x6) (x3,x7) ---- */
    vpermq    $0x1b, %ymm1, %ymm1     /* reverse: ascending | descending */
    vpcmpgtq  %ymm1, %ymm0, %ymm2     /* mask = (ymm0 > ymm1) per lane */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm3  /* minima */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm4  /* maxima */
    vmovdqa   %ymm3, %ymm0
    vmovdqa   %ymm4, %ymm1

    /* ---- merge the 4-element bitonic half x0..x3 ---- */
    /* (0,2) */
    vpermq    $0xc6, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (1,3) */
    vpermq    $0x6c, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (0,1) */
    vpermq    $0xe1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* (2,3) */
    vpermq    $0xb4, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    /* ---- merge the 4-element bitonic half x4..x7 ---- */
    /* (0,2) */
    vpermq    $0xc6, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xc4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (1,3) */
    vpermq    $0x6c, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0x64, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (0,1) */
    vpermq    $0xe1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xe0, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* (2,3) */
    vpermq    $0xb4, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpermq    $0xa4, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    /* store the sorted block and advance */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    subq    $8, %rdi
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

    .size   sort8, .-sort8
