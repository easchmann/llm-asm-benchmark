/*
 * sort8 - sort each group of 8 consecutive long integers in ascending order
 *
 * void sort8(long n, long *a)
 *
 * n: number of elements (positive multiple of 8), passed in RDI
 * a: pointer to array of long (64-bit signed), passed in RSI
 *
 * Uses AVX2 (YMM registers) to implement a 19-comparator optimal sorting network
 * on each group of 8 elements. The 8 elements are held in two YMM registers
 * (4 elements each). Signed 64-bit min/max is synthesized with vpcmpgtq +
 * bitwise logic (vpandn, vpand, vpor). All shuffles use only AVX2 instructions
 * that are valid for 256-bit registers (vpermq within 128-bit lanes, vperm2i128
 * for cross-lane movement).
 */

.section .text
.balign 32
.globl sort8
.type sort8, @function

sort8:
    /* Arguments:
     *   RDI = n (number of elements)
     *   RSI = a (pointer to array)
     */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $3, %rcx              /* rcx = n / 8 (number of groups) */
    test    %rcx, %rcx
    jz      .Ldone                /* if n == 0, nothing to do */

.Lloop:
    /* Load 8 elements (64 bytes) into YMM0 (first 4) and YMM1 (next 4) */
    vmovdqu (%rsi), %ymm0         /* a[0..3] */
    vmovdqu 32(%rsi), %ymm1       /* a[4..7] */

    /* ------------------------------------------------------------------
     * Step 1: Pairwise sort (0,1) (2,3) in ymm0; (4,5) (6,7) in ymm1
     * Shuffle control 0xB1: swap adjacent lanes within each 128-bit lane
     * ------------------------------------------------------------------ */
    vpermq  $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm3
    vpandn  %ymm3, %ymm0, %ymm4
    vpand   %ymm3, %ymm2, %ymm5
    vpor    %ymm5, %ymm4, %ymm4            /* ymm4 = min */
    vpand   %ymm3, %ymm0, %ymm5
    vpandn  %ymm3, %ymm2, %ymm2
    vpor    %ymm2, %ymm5, %ymm5            /* ymm5 = max */
    vblendpd $0xA, %ymm5, %ymm4, %ymm0     /* blend min/max -> [min,max,min,max] */

    vpermq  $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vpandn  %ymm3, %ymm1, %ymm4
    vpand   %ymm3, %ymm2, %ymm5
    vpor    %ymm5, %ymm4, %ymm4
    vpand   %ymm3, %ymm1, %ymm5
    vpandn  %ymm3, %ymm2, %ymm2
    vpor    %ymm2, %ymm5, %ymm5
    vblendpd $0xA, %ymm5, %ymm4, %ymm1

    /* ------------------------------------------------------------------
     * Step 2: Merge pairs (0,2) (1,3) in ymm0; (4,6) (5,7) in ymm1
     * Use vperm2i128 to swap 128-bit halves, then lane-wise compare.
     * ------------------------------------------------------------------ */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm3
    vpandn  %ymm3, %ymm0, %ymm4
    vpand   %ymm3, %ymm2, %ymm5
    vpor    %ymm5, %ymm4, %ymm4
    vpand   %ymm3, %ymm0, %ymm5
    vpandn  %ymm3, %ymm2, %ymm2
    vpor    %ymm2, %ymm5, %ymm5
    vperm2i128 $0x20, %ymm4, %ymm5, %ymm0  /* [min02, min13, max02, max13] */

    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vpandn  %ymm3, %ymm1, %ymm4
    vpand   %ymm3, %ymm2, %ymm5
    vpor    %ymm5, %ymm4, %ymm4
    vpand   %ymm3, %ymm1, %ymm5
    vpandn  %ymm3, %ymm2, %ymm2
    vpor    %ymm2, %ymm5, %ymm5
    vperm2i128 $0x20, %ymm4, %ymm5, %ymm1

    /* ------------------------------------------------------------------
     * Step 3: Sort middle elements (1,2) in ymm0; (5,6) in ymm1
     * Compare lane1 (low-half lane1) with lane2 (high-half lane0).
     * ------------------------------------------------------------------ */
    /* ---- ymm0 ---- */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   /* ymm2 = [c,d,a,b] */
    vpermq     $0x41, %ymm0, %ymm3          /* ymm3 = [b,a,c,d] (swap low half) */
    vpcmpgtq   %ymm3, %ymm2, %ymm4
    vpandn     %ymm4, %ymm3, %ymm5
    vpand      %ymm4, %ymm2, %ymm6
    vpor       %ymm6, %ymm5, %ymm5          /* ymm5[0] = min(b,c) */
    vpand      %ymm4, %ymm3, %ymm6
    vpandn     %ymm4, %ymm2, %ymm2
    vpor       %ymm2, %ymm6, %ymm6          /* ymm6[0] = max(b,c) */
    /* update ymm0[1] with min, ymm0[2] with max */
    vpermq     $0x00, %ymm5, %ymm7          /* ymm7 low half = [min,min] */
    vblendpd   $0x2, %ymm7, %ymm0, %ymm0    /* replace lane1 */
    vpermq     $0x00, %ymm6, %ymm7          /* ymm7 low half = [max,max] */
    vperm2i128 $0x00, %ymm7, %ymm7, %ymm7   /* duplicate low half -> [max,max,max,max] */
    vblendpd   $0x4, %ymm7, %ymm0, %ymm0    /* replace lane2 */

    /* ---- ymm1 ---- */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpermq     $0x41, %ymm1, %ymm3
    vpcmpgtq   %ymm3, %ymm2, %ymm4
    vpandn     %ymm4, %ymm3, %ymm5
    vpand      %ymm4, %ymm2, %ymm6
    vpor       %ymm6, %ymm5, %ymm5
    vpand      %ymm4, %ymm3, %ymm6
    vpandn     %ymm4, %ymm2, %ymm2
    vpor       %ymm2, %ymm6, %ymm6
    vpermq     $0x00, %ymm5, %ymm7
    vblendpd   $0x2, %ymm7, %ymm1, %ymm1
    vpermq     $0x00, %ymm6, %ymm7
    vperm2i128 $0x00, %ymm7, %ymm7, %ymm7
    vblendpd   $0x4, %ymm7, %ymm1, %ymm1

    /* ------------------------------------------------------------------
     * Step 4: Merge the two sorted halves (0,4) (1,5) (2,6) (3,7)
     * Direct lane-wise compare between ymm0 and ymm1.
     * ------------------------------------------------------------------ */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpandn  %ymm2, %ymm0, %ymm3
    vpand   %ymm2, %ymm1, %ymm4
    vpor    %ymm4, %ymm3, %ymm3            /* ymm3 = min(ymm0,ymm1) */
    vpand   %ymm2, %ymm0, %ymm4
    vpandn  %ymm2, %ymm1, %ymm1
    vpor    %ymm1, %ymm4, %ymm4            /* ymm4 = max(ymm0,ymm1) */
    vmovdqa %ymm3, %ymm0
    vmovdqa %ymm4, %ymm1

    /* ------------------------------------------------------------------
     * Step 5: Cross-register comparators (2,4) and (3,5)
     * ymm0[2] vs ymm1[0], ymm0[3] vs ymm1[1]
     * Duplicate low half of ymm1 to high half of a temporary.
     * ------------------------------------------------------------------ */
    vperm2i128 $0x00, %ymm1, %ymm1, %ymm2   /* ymm2 = [a4,a5,a4,a5] */
    vpcmpgtq   %ymm0, %ymm2, %ymm3
    vpandn     %ymm3, %ymm0, %ymm4
    vpand      %ymm3, %ymm2, %ymm5
    vpor       %ymm5, %ymm4, %ymm4          /* ymm4 = min */
    vpand      %ymm3, %ymm0, %ymm5
    vpandn     %ymm3, %ymm2, %ymm2
    vpor       %ymm2, %ymm5, %ymm5          /* ymm5 = max */
    vblendpd   $0xC, %ymm4, %ymm0, %ymm0    /* update ymm0[2], ymm0[3] with min */
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm6   /* bring max lanes 2,3 to 0,1 */
    vblendpd   $0x3, %ymm6, %ymm1, %ymm1    /* update ymm1[0], ymm1[1] with max */

    /* ------------------------------------------------------------------
     * Step 6: Final comparator (3,4) -> ymm0[3] vs ymm1[0]
     * Move ymm1[0] to lane3 of a temporary.
     * ------------------------------------------------------------------ */
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2   /* ymm2 = [a6,a7,a4,a5] */
    vpermq     $0x14, %ymm2, %ymm2          /* swap high half -> [a6,a7,a5,a4] */
    vpcmpgtq   %ymm0, %ymm2, %ymm3
    vpandn     %ymm3, %ymm0, %ymm4
    vpand      %ymm3, %ymm2, %ymm5
    vpor       %ymm5, %ymm4, %ymm4          /* ymm4 = min */
    vpand      %ymm3, %ymm0, %ymm5
    vpandn     %ymm3, %ymm2, %ymm2
    vpor       %ymm2, %ymm5, %ymm5          /* ymm5 = max */
    vblendpd   $0x8, %ymm4, %ymm0, %ymm0    /* update ymm0[3] with min */
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm6   /* ymm6 = [max2,max3,max0,max1] */
    vpermq     $0x41, %ymm6, %ymm6          /* swap low half -> [max3,max2,...] */
    vblendpd   $0x1, %ymm6, %ymm1, %ymm1    /* update ymm1[0] with max */

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance to next group */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret

.size sort8, .-sort8
