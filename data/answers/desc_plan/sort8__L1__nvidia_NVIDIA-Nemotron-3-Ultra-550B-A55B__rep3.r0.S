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
 * bitwise logic (vpandn, vpand, vpor) to avoid the implicit-mask register
 * requirement of vblendvpd.
 */

#include <asm/asm.h>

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
     * Shuffle control 0xB1: swap adjacent lanes (0<->1, 2<->3)
     * ------------------------------------------------------------------ */
    vpermq  $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3            /* ymm3 = min */
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4            /* ymm4 = max */
    vblendpd $0xA, %ymm4, %ymm3, %ymm0     /* blend min/max -> [min,max,min,max] */

    vpermq  $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm5
    vpandn  %ymm5, %ymm1, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3
    vpand   %ymm5, %ymm1, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm1

    /* ------------------------------------------------------------------
     * Step 2: Merge pairs (0,2) (1,3) in ymm0; (4,6) (5,7) in ymm1
     * Shuffle control 0x4E: swap lanes 0<->2, 1<->3
     * ------------------------------------------------------------------ */
    vpermq  $0x4E, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm0     /* [min,min,max,max] */

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm5
    vpandn  %ymm5, %ymm1, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3
    vpand   %ymm5, %ymm1, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm1

    /* ------------------------------------------------------------------
     * Step 3: Sort middle elements (1,2) in ymm0; (5,6) in ymm1
     * Shuffle control 0xD8: swap lanes 1<->2
     * ------------------------------------------------------------------ */
    vpermq  $0xD8, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm0

    vpermq  $0xD8, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm5
    vpandn  %ymm5, %ymm1, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3
    vpand   %ymm5, %ymm1, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm1

    /* ------------------------------------------------------------------
     * Step 4: Merge the two sorted halves (0,4) (1,5) (2,6) (3,7)
     * Direct compare between ymm0 and ymm1 (corresponding lanes)
     * ------------------------------------------------------------------ */
    vpcmpgtq %ymm0, %ymm1, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm1, %ymm4
    vpor    %ymm4, %ymm3, %ymm3            /* ymm3 = min(ymm0,ymm1) */
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm1, %ymm2
    vpor    %ymm2, %ymm4, %ymm4            /* ymm4 = max(ymm0,ymm1) */
    vmovdqa %ymm3, %ymm0                   /* ymm0 = mins */
    vmovdqa %ymm4, %ymm1                   /* ymm1 = maxs */

    /* ------------------------------------------------------------------
     * Step 5: Cross-register comparators (2,4) and (3,5)
     * ymm0[2] vs ymm1[0], ymm0[3] vs ymm1[1]
     * Shuffle ymm1 with 0x4E to bring lanes 0,1 to positions 2,3
     * ------------------------------------------------------------------ */
    vpermq  $0x4E, %ymm1, %ymm2            /* ymm2 = [y1[2],y1[3],y1[0],y1[1]] */
    vpcmpgtq %ymm0, %ymm2, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3            /* ymm3 = min */
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4            /* ymm4 = max */
    /* Update ymm0 lanes 2,3 with min (ymm3 lanes 2,3) */
    vblendpd $0xC, %ymm3, %ymm0, %ymm0
    /* Update ymm1 lanes 0,1 with max (which are in ymm4 lanes 2,3) */
    vpermq  $0x4E, %ymm4, %ymm2            /* bring max lanes 2,3 to 0,1 */
    vblendpd $0x3, %ymm2, %ymm1, %ymm1

    /* ------------------------------------------------------------------
     * Step 6: Final comparator (3,4) -> ymm0[3] vs ymm1[0]
     * Shuffle ymm1 with 0x1B (reverse) to bring lane 0 to lane 3
     * ------------------------------------------------------------------ */
    vpermq  $0x1B, %ymm1, %ymm2            /* ymm2 = [y1[3],y1[2],y1[1],y1[0]] */
    vpcmpgtq %ymm0, %ymm2, %ymm5
    vpandn  %ymm5, %ymm0, %ymm3
    vpand   %ymm5, %ymm2, %ymm4
    vpor    %ymm4, %ymm3, %ymm3            /* min */
    vpand   %ymm5, %ymm0, %ymm4
    vpandn  %ymm5, %ymm2, %ymm2
    vpor    %ymm2, %ymm4, %ymm4            /* max */
    /* Update ymm0 lane 3 with min */
    vblendpd $0x8, %ymm3, %ymm0, %ymm0
    /* Update ymm1 lane 0 with max (in ymm4 lane 3) */
    vpermq  $0x1B, %ymm4, %ymm2            /* bring max lane 3 to lane 0 */
    vblendpd $0x1, %ymm2, %ymm1, %ymm1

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
