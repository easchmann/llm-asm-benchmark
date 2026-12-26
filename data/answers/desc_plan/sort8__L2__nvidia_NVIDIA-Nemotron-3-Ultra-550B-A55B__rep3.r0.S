/* sort8.S - AVX2 implementation of sorting 8-element groups in place */
#include <sys/asm.h>

.text
.globl sort8
.type sort8, @function
.align 16

sort8:
    /* RDI = n (number of elements, multiple of 8) */
    /* RSI = pointer to array of long */
    /* We process n/8 groups of 8 elements (64 bytes each) */

    shrq    $3, %rdi            # rdi = number of groups
    testq   %rdi, %rdi
    jz      .Ldone              # should not happen per spec (n>0), but safe

.Lgroup_loop:
    /* Load 8 elements (64 bytes) into ymm0 (first 4) and ymm1 (next 4) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ================================================================
     * 8-element sorting network (20 comparators, grouped into stages)
     * ymm0 holds positions 0-3, ymm1 holds positions 4-7
     * Temporaries: ymm2-ymm7
     * ================================================================ */

    /* ----- Stage 1: (0,1), (2,3), (4,5), (6,7) ----- */
    /* Sort adjacent pairs in each half */
    vmovdqa   %ymm0, %ymm2
    vpermq    $0x11, %ymm0, %ymm2          # swap lanes 0<->1, 2<->3
    vpminq    %ymm2, %ymm0, %ymm3
    vpmaxq    %ymm2, %ymm0, %ymm4
    vpblendd  $0xCC, %ymm3, %ymm4, %ymm0   # blend min/max -> sorted pairs

    vmovdqa   %ymm1, %ymm2
    vpermq    $0x11, %ymm1, %ymm2
    vpminq    %ymm2, %ymm1, %ymm3
    vpmaxq    %ymm2, %ymm1, %ymm4
    vpblendd  $0xCC, %ymm3, %ymm4, %ymm1

    /* ----- Stage 2: (0,2), (1,3), (4,6), (5,7) ----- */
    /* Cross-lane pairs within each half */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # swap 128-bit halves
    vpminq     %ymm2, %ymm0, %ymm3
    vpmaxq     %ymm2, %ymm0, %ymm4
    vpblendd   $0xF0, %ymm3, %ymm4, %ymm0   # blend -> sorted 4-element halves

    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpminq     %ymm2, %ymm1, %ymm3
    vpmaxq     %ymm2, %ymm1, %ymm4
    vpblendd   $0xF0, %ymm3, %ymm4, %ymm1

    /* ----- Stage 3: (1,2), (5,6) ----- */
    /* Compare-exchange middle two elements of each half (lanes 1 and 2) */
    /* --- ymm0 (lanes 1,2) --- */
    vpermq     $0x11, %ymm0, %ymm2          # ymm2 = [a1,a0,a3,a2]
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm3   # ymm3 = [a2,a3,a0,a1]
    vpminq     %ymm3, %ymm2, %ymm4          # ymm4[0] = min(a1,a2)
    vpmaxq     %ymm3, %ymm2, %ymm5          # ymm5[0] = max(a1,a2)
    vpermq     $0x11, %ymm4, %ymm6          # ymm6 has min in lane1
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm7   # ymm7 has max in lane2
    vpblendd   $0x0C, %ymm0, %ymm6, %ymm0   # update lane1
    vpblendd   $0x30, %ymm0, %ymm7, %ymm0   # update lane2

    /* --- ymm1 (lanes 1,2) --- */
    vpermq     $0x11, %ymm1, %ymm2
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm3
    vpminq     %ymm3, %ymm2, %ymm4
    vpmaxq     %ymm3, %ymm2, %ymm5
    vpermq     $0x11, %ymm4, %ymm6
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm7
    vpblendd   $0x0C, %ymm1, %ymm6, %ymm1
    vpblendd   $0x30, %ymm1, %ymm7, %ymm1

    /* ----- Stage 4: (0,4), (1,5), (2,6), (3,7) ----- */
    /* Vertical compare-exchange between corresponding lanes */
    vmovdqa    %ymm0, %ymm2
    vmovdqa    %ymm1, %ymm3
    vpminq     %ymm3, %ymm2, %ymm0          # ymm0 = min(ymm0, ymm1)
    vpmaxq     %ymm3, %ymm2, %ymm1          # ymm1 = max(ymm0, ymm1)

    /* ----- Stage 5: (2,4), (3,5) ----- */
    /* Cross compare-exchange: ymm0[2] with ymm1[0], ymm0[3] with ymm1[1] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # bring ymm0[2,3] to lanes 0,1
    vpminq     %ymm1, %ymm2, %ymm3          # mins in lanes 0,1
    vpmaxq     %ymm1, %ymm2, %ymm4          # maxs in lanes 0,1
    vpblendd   $0x0F, %ymm2, %ymm3, %ymm2   # replace lanes 0,1 of ymm2 with mins
    vperm2i128 $0x01, %ymm2, %ymm2, %ymm0   # swap back -> ymm0 updated
    vpblendd   $0x0F, %ymm1, %ymm4, %ymm1   # replace ymm1 lanes 0,1 with maxs

    /* ----- Stage 6: (1,2), (3,4), (5,6) ----- */
    /* (1,2) in ymm0 */
    vpermq     $0x11, %ymm0, %ymm2
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm3
    vpminq     %ymm3, %ymm2, %ymm4
    vpmaxq     %ymm3, %ymm2, %ymm5
    vpermq     $0x11, %ymm4, %ymm6
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm7
    vpblendd   $0x0C, %ymm0, %ymm6, %ymm0
    vpblendd   $0x30, %ymm0, %ymm7, %ymm0

    /* (3,4): ymm0[3] with ymm1[0] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # ymm2 = [a2,a3,a0,a1]
    vpermq     $0x11, %ymm2, %ymm2          # ymm2 = [a3,a2,a1,a0] -> a3 in lane0
    vpminq     %ymm1, %ymm2, %ymm3          # ymm3[0] = min(a3,b0)
    vpmaxq     %ymm1, %ymm2, %ymm4          # ymm4[0] = max(a3,b0)
    /* put min back to ymm0[3] */
    vpermq     $0x11, %ymm3, %ymm5
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm5   # ymm5 has min in lane3
    vpblendd   $0xC0, %ymm0, %ymm5, %ymm0   # update lane3
    /* put max back to ymm1[0] */
    vpblendd   $0x03, %ymm1, %ymm4, %ymm1   # update lane0

    /* (5,6) in ymm1 */
    vpermq     $0x11, %ymm1, %ymm2
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm3
    vpminq     %ymm3, %ymm2, %ymm4
    vpmaxq     %ymm3, %ymm2, %ymm5
    vpermq     $0x11, %ymm4, %ymm6
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm7
    vpblendd   $0x0C, %ymm1, %ymm6, %ymm1
    vpblendd   $0x30, %ymm1, %ymm7, %ymm1

    /* ----- Stage 7: (3,4) ----- */
    /* Final cross compare-exchange: ymm0[3] with ymm1[0] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq     $0x11, %ymm2, %ymm2
    vpminq     %ymm1, %ymm2, %ymm3
    vpmaxq     %ymm1, %ymm2, %ymm4
    vpermq     $0x11, %ymm3, %ymm5
    vperm2i128 $0x01, %ymm5, %ymm5, %ymm5
    vpblendd   $0xC0, %ymm0, %ymm5, %ymm0
    vpblendd   $0x03, %ymm1, %ymm4, %ymm1

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance to next group */
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
