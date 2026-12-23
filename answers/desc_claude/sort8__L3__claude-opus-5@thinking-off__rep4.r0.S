    .text
    .globl sort8
    .type sort8, @function

/* void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8)
 *   rsi = a
 *
 * Sorts each consecutive group of 8 longs ascending, in place.
 *
 * Strategy: bitonic sorting network for 8 elements, SIMD over the 8
 * values of one group held in two YMM registers:
 *     ymm0 = a[0], a[1], a[2], a[3]   (lane order low->high)
 *     ymm1 = a[4], a[5], a[6], a[7]
 *
 * Signed 64-bit min/max is emulated with vpcmpgtq + vblendvpd since
 * AVX2 has no vpminsq/vpmaxsq.
 *
 * Comparator layers (bitonic sort of 8 producing ascending order):
 *   S1: (0,1)^ (2,3)v (4,5)^ (6,7)v
 *   S2: (0,2)^ (1,3)^ (4,6)v (5,7)v
 *   S3: (0,1)^ (2,3)^ (4,5)v (6,7)v
 *   S4: (0,4)^ (1,5)^ (2,6)^ (3,7)^
 *   S5: (0,2)^ (1,3)^ (4,6)^ (5,7)^
 *   S6: (0,1)^ (2,3)^ (4,5)^ (6,7)^
 * ('^' = ascending, 'v' = descending)
 */

sort8:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Masks selecting which lanes keep min vs max for the
     * direction-alternating layers. A set (sign) bit in a blend mask
     * lane selects the second operand of vblendvpd. */

    /* mask_dir1: for S1 we need pairs (0,1) ascending, (2,3) descending
     * within ymm0, and (4,5) ascending, (6,7) descending within ymm1.
     * We compute full-vector min and max, then pick per lane.
     * Lane layout after the pairwise shuffle (see below):
     *   lane0 <- pair0 lo slot, lane1 <- pair0 hi slot,
     *   lane2 <- pair1 lo slot, lane3 <- pair1 hi slot
     * Ascending pair wants (min,max); descending wants (max,min).
     */
    vmovdqa .Lm_s1(%rip), %ymm8      /* S1 lane selector            */
    vmovdqa .Lm_s2(%rip), %ymm9      /* S2/S3 lane selector (ymm1)  */
    vmovdqa .Lm_asc2(%rip), %ymm10   /* ascending (x,y)->(min,max) by 2 */
    vmovdqa .Lm_asc1(%rip), %ymm11   /* ascending (x,y)->(min,max) by 1 */

    movq    %rsi, %rdx               /* current group pointer */
    shrq    $3, %rdi                 /* number of groups      */

.Lloop:
    vmovdqu (%rdx),   %ymm0          /* a[0..3] */
    vmovdqu 32(%rdx), %ymm1          /* a[4..7] */

/* ---------------- S1: compare distance 1, mixed directions -------- */
    /* Pair up neighbours: swap lanes within each 128-bit-pair step.
     * vpermq 0xB1 = (1,0,3,2): lane i swapped with its neighbour. */
    vpermq  $0xB1, %ymm0, %ymm2
    vpermq  $0xB1, %ymm1, %ymm3

    /* min/max of ymm0 vs ymm2 */
    vpcmpgtq %ymm2, %ymm0, %ymm4     /* ymm4 = ymm0 > ymm2 */
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm5   /* ymm5 = min */
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm6   /* ymm6 = max */
    /* select: lanes 0,2 -> ... per mask (0,1) asc, (2,3) desc */
    vblendvpd %ymm8, %ymm6, %ymm5, %ymm0

    vpcmpgtq %ymm3, %ymm1, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm1, %ymm5
    vblendvpd %ymm4, %ymm1, %ymm3, %ymm6
    vblendvpd %ymm8, %ymm6, %ymm5, %ymm1

/* ---------------- S2: compare distance 2, ymm0 asc / ymm1 desc ---- */
    /* vpermq 0x4E = (2,3,0,1): swap the two 128-bit halves,
     * pairing lane0<->lane2 and lane1<->lane3. */
    vpermq  $0x4E, %ymm0, %ymm2
    vpermq  $0x4E, %ymm1, %ymm3

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
    vblendvpd %ymm10, %ymm6, %ymm5, %ymm0   /* ascending */

    vpcmpgtq %ymm3, %ymm1, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm1, %ymm5
    vblendvpd %ymm4, %ymm1, %ymm3, %ymm6
    vblendvpd %ymm10, %ymm5, %ymm6, %ymm1   /* descending (swapped) */

/* ---------------- S3: compare distance 1, ymm0 asc / ymm1 desc ---- */
    vpermq  $0xB1, %ymm0, %ymm2
    vpermq  $0xB1, %ymm1, %ymm3

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
    vblendvpd %ymm11, %ymm6, %ymm5, %ymm0   /* ascending */

    vpcmpgtq %ymm3, %ymm1, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm1, %ymm5
    vblendvpd %ymm4, %ymm1, %ymm3, %ymm6
    vblendvpd %ymm11, %ymm5, %ymm6, %ymm1   /* descending (swapped) */

/* Now ymm0 holds an ascending run of 4 and ymm1 a descending run of 4,
 * so (ymm0, ymm1) together form a bitonic sequence of 8. */

/* ---------------- S4: compare distance 4 (ymm0 vs ymm1) ----------- */
    vpcmpgtq %ymm1, %ymm0, %ymm4     /* ymm0 > ymm1 */
    vblendvpd %ymm4, %ymm1, %ymm0, %ymm5   /* min -> low half  */
    vblendvpd %ymm4, %ymm0, %ymm1, %ymm6   /* max -> high half */
    vmovapd %ymm5, %ymm0
    vmovapd %ymm6, %ymm1

/* ---------------- S5: compare distance 2, both ascending ---------- */
    vpermq  $0x4E, %ymm0, %ymm2
    vpermq  $0x4E, %ymm1, %ymm3

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
    vblendvpd %ymm10, %ymm6, %ymm5, %ymm0

    vpcmpgtq %ymm3, %ymm1, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm1, %ymm5
    vblendvpd %ymm4, %ymm1, %ymm3, %ymm6
    vblendvpd %ymm10, %ymm6, %ymm5, %ymm1

/* ---------------- S6: compare distance 1, both ascending ---------- */
    vpermq  $0xB1, %ymm0, %ymm2
    vpermq  $0xB1, %ymm1, %ymm3

    vpcmpgtq %ymm2, %ymm0, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm5
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm6
    vblendvpd %ymm11, %ymm6, %ymm5, %ymm0

    vpcmpgtq %ymm3, %ymm1, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm1, %ymm5
    vblendvpd %ymm4, %ymm1, %ymm3, %ymm6
    vblendvpd %ymm11, %ymm6, %ymm5, %ymm1

    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)

    addq    $64, %rdx
    decq    %rdi
    jnz     .Lloop

    vzeroupper
.Ldone:
    ret
    .size sort8, .-sort8

    .section .rodata
    .align 32
/* Selector for S1 (distance-1 compare, pair0 ascending, pair1 descending).
 * vblendvpd picks operand2 where the lane's sign bit is set.
 * Called as: vblendvpd mask, MAX, MIN, dst  => lane = mask ? MAX : MIN.
 * Ascending pair (lanes 0,1): want (min, max) -> (0, 1)
 * Descending pair (lanes 2,3): want (max, min) -> (1, 0)      */
.Lm_s1:
    .quad 0x0000000000000000      /* lane0: min */
    .quad 0x8000000000000000      /* lane1: max */
    .quad 0x8000000000000000      /* lane2: max */
    .quad 0x0000000000000000      /* lane3: min */

/* Unused direction selector kept for symmetry/documentation. */
.Lm_s2:
    .quad 0x0000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x8000000000000000

/* Ascending, compare distance 2 (lane i vs lane i^2):
 * lanes 0,1 keep min; lanes 2,3 keep max. */
.Lm_asc2:
    .quad 0x0000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x8000000000000000

/* Ascending, compare distance 1 (lane i vs lane i^1):
 * lanes 0,2 keep min; lanes 1,3 keep max. */
.Lm_asc1:
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
