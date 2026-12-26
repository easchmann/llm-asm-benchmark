    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *
 * rdi = n (positive multiple of 8), rsi = a
 *
 * Sorts each consecutive group of 8 longs ascending, in place.
 *
 * Strategy: Batcher odd-even merge sorting network for n=8
 * (19 comparators, 6 depth) applied to two YMM registers:
 *   ymm0 = a[0],a[1],a[2],a[3]   (lanes 0..3)
 *   ymm1 = a[4],a[5],a[6],a[7]   (lanes 4..7)
 *
 * 64-bit signed min/max are emulated:
 *   mask = vpcmpgtq(x, y)        ; mask lane = all-ones where x > y
 *   min  = vblendvpd(x, y, mask) ; mask set -> take y (=x>y -> y) else x
 *   max  = vblendvpd(y, x, mask) ; mask set -> take x
 *
 * vblendvpd dst, src2, src1, mask  (AT&T: vblendvpd %mask,%src1,%src2,%dst)
 * selects, per 64-bit lane: mask_high_bit ? src1 : src2.
 */

sort8:
    testq   %rdi, %rdi
    jle     .Ldone
    shrq    $3, %rdi                 /* rdi = number of groups */
    jz      .Ldone

    /* Constant: index vector for cross-lane gathers is built per-use
       with immediate permutes, so no memory constants are required. */

.Lloop:
    vmovdqu (%rsi), %ymm0            /* ymm0 = a0 a1 a2 a3 */
    vmovdqu 32(%rsi), %ymm1          /* ymm1 = a4 a5 a6 a7 */

    /* ---------------- Layer 1: (0,1) (2,3) (4,5) (6,7) ----------------
       Within each 128-bit half, compare lane pairs: swap the two qwords
       of each 128-bit half to get the partner vector. */
    vpermilpd $0x5, %ymm0, %ymm2     /* ymm2 = a1 a0 a3 a2 */
    vpermilpd $0x5, %ymm1, %ymm3     /* ymm3 = a5 a4 a7 a6 */

    vpcmpgtq %ymm2, %ymm0, %ymm4     /* ymm4 = (x > partner) */
    vpcmpgtq %ymm3, %ymm1, %ymm5

    /* min into even lanes, max into odd lanes:
       result lane i = (i even) ? min(x_i,p_i) : max(x_i,p_i)
       min(x,p) = mask ? p : x ;  max(x,p) = mask ? x : p
       Build both then blend by lane parity. */
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6   /* ymm6 = min lanewise */
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7   /* ymm7 = max lanewise */
    vblendpd  $0xA, %ymm7, %ymm6, %ymm0    /* lanes 1,3 from max; 0,2 from min */

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0xA, %ymm7, %ymm6, %ymm1
    /* Now: a0<=a1, a2<=a3, a4<=a5, a6<=a7 */

    /* ---------------- Layer 2: (0,2) (1,3) (4,6) (5,7) ----------------
       Swap the two 128-bit halves to get partners. */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2  /* ymm2 = a2 a3 a0 a1 */
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm3  /* ymm3 = a6 a7 a4 a5 */

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6   /* min */
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7   /* max */
    vblendpd  $0xC, %ymm7, %ymm6, %ymm0    /* low half min, high half max */

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0xC, %ymm7, %ymm6, %ymm1
    /* Now: a0<=a2, a1<=a3, a4<=a6, a5<=a7 */

    /* ---------------- Layer 3: (1,2) (5,6) ----------------
       Partner for lane1 is lane2 and vice versa; lanes 0,3 unchanged.
       Partner vector: permute4x64 pattern [0,2,1,3]. */
    vpermq  $0xD8, %ymm0, %ymm2      /* 0xD8 = 3,1,2,0 -> a0 a2 a1 a3 */
    vpermq  $0xD8, %ymm1, %ymm3      /* a4 a6 a5 a7 */

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6   /* min */
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7   /* max */
    /* lane0: keep original (min==orig anyway, partner is itself) */
    /* want lane1 = min, lane2 = max, lanes 0,3 = original */
    vblendpd  $0x4, %ymm7, %ymm6, %ymm6    /* lane2 <- max, others min */
    vblendpd  $0x9, %ymm0, %ymm6, %ymm0    /* lanes 0,3 <- original */

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm6
    vblendpd  $0x9, %ymm1, %ymm6, %ymm1
    /* Now each half (a0..a3) and (a4..a7) is fully sorted ascending. */

    /* ---------------- Layer 4: (0,4) (1,5) (2,6) (3,7) ----------------
       Pure lo/hi compare: ymm0 gets elementwise min, ymm1 gets max. */
    vpcmpgtq %ymm1, %ymm0, %ymm4     /* lo > hi ? */
    vblendvpd %ymm4, %ymm1, %ymm0, %ymm2   /* ymm2 = min(lo,hi) */
    vblendvpd %ymm4, %ymm0, %ymm1, %ymm3   /* ymm3 = max(lo,hi) */
    vmovdqa  %ymm2, %ymm0
    vmovdqa  %ymm3, %ymm1
    /* Now a0<=a4, a1<=a5, a2<=a6, a3<=a7 */

    /* ---------------- Layer 5: (2,4) (3,5) ----------------
       These cross registers: lanes 2,3 of ymm0 vs lanes 0,1 of ymm1.
       Extract the relevant 128-bit halves and compare them.          */
    vextractf128 $0x1, %ymm0, %xmm4  /* xmm4 = a2 a3 */
    vextractf128 $0x0, %ymm1, %xmm5  /* xmm5 = a4 a5 */

    vpcmpgtq %xmm5, %xmm4, %xmm6     /* a2>a4 ? / a3>a5 ? */
    vblendvpd %xmm6, %xmm5, %xmm4, %xmm2   /* min -> goes to lanes 2,3 */
    vblendvpd %xmm6, %xmm4, %xmm5, %xmm3   /* max -> goes to lanes 4,5 */

    vinsertf128 $0x1, %xmm2, %ymm0, %ymm0  /* a0 a1 min min */
    vinsertf128 $0x0, %xmm3, %ymm1, %ymm1  /* max max a6 a7 */

    /* ---------------- Layer 6: (1,2) (3,4) (5,6) ----------------
       (1,2) and (5,6) are within-register, lane1<->lane2 (as layer 3).
       (3,4) crosses: lane3 of ymm0 vs lane0 of ymm1.
       Do the crossing comparator first via scalar-free vector ops:
       build partner vectors by shifting across registers.            */

    /* (3,4): compare ymm0 lane3 with ymm1 lane0.
       Make p0 = broadcast of ymm1 lane0 into ymm0's lane3 position,
       and p1 = broadcast of ymm0 lane3 into ymm1's lane0 position. */
    vpermq  $0x00, %ymm1, %ymm2      /* ymm2 = a4 a4 a4 a4 */
    vpermq  $0xFF, %ymm0, %ymm3      /* ymm3 = a3 a3 a3 a3 */

    vpcmpgtq %ymm2, %ymm0, %ymm4     /* lane3: a3 > a4 ? */
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6   /* lane3 = min(a3,a4) */
    vblendpd  $0x8, %ymm6, %ymm0, %ymm0    /* only lane3 updated */

    vpcmpgtq %ymm1, %ymm3, %ymm5     /* lane0: a3 > a4 ? */
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7   /* lane0 = max? careful: */
    /* vblendvpd(mask, src1=%ymm3, src2=%ymm1) -> mask ? ymm3 : ymm1
       mask set (a3>a4) -> a3 (the max); clear -> a4 (the max). Correct. */
    vblendpd  $0x1, %ymm7, %ymm1, %ymm1    /* only lane0 updated */

    /* (1,2) in ymm0 and (5,6) in ymm1 */
    vpermq  $0xD8, %ymm0, %ymm2      /* partner: lanes 1,2 swapped */
    vpermq  $0xD8, %ymm1, %ymm3

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm6
    vblendpd  $0x9, %ymm0, %ymm6, %ymm0

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm6
    vblendpd  $0x9, %ymm1, %ymm6, %ymm1

    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop

    vzeroupper
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
