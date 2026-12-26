.section .text
.align 16
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements, multiple of 8)
       rsi = a (pointer to array of long) */
    testq %rdi, %rdi
    jz .Ldone

.Lloop:
    /* Load 8 elements (64 bytes) from memory into YMM4 */
    vmovdqu (%rsi), %ymm4

    /* ================================================================
     * BITONIC SORT NETWORK FOR 8 ELEMENTS (AVX2)
     *
     * Strategy:
     * 1. Sort low 4 elements (indices 0-3) ASCENDING.
     * 2. Sort high 4 elements (indices 4-7) DESCENDING.
     *    -> Array is now a bitonic sequence (ascending then descending).
     * 3. Bitonic Merge 8 (Ascending).
     *
     * This avoids cross-lane permutations required by the optimal
     * 19-comparator network, using only vpermq (in-lane) and
     * vperm2i128 (cross-lane 128-bit swap).
     * ================================================================ */

    /* ------------------------------------------------------------
     * STEP 1: Sort Low 128-bit Lane (indices 0,1,2,3) ASCENDING
     * Network: (0,1)(2,3) -> (0,2)(1,3) -> (1,2)
     * ------------------------------------------------------------ */

    /* Stage 1.1: Stride 1 pairs (0,1) (2,3) */
    vpermq  $0x4E, %ymm4, %ymm5          /* Swap adjacent pairs per lane (0<->1, 2<->3) */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x55, %ymm7, %ymm6, %ymm4  /* Mask 0101: even idx from min, odd from max */

    /* Stage 1.2: Stride 2 pairs (0,2) (1,3) */
    vpermq  $0xB1, %ymm4, %ymm5          /* Swap pairs per lane (0<->2, 1<->3) */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x33, %ymm7, %ymm6, %ymm4  /* Mask 0011: idx 0,1 from min; 2,3 from max */

    /* Stage 1.3: Stride 1 pair (1,2) */
    vpermq  $0xC9, %ymm4, %ymm5          /* Swap 1<->2 in each lane (0xC9 = 11 00 10 01) */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x66, %ymm7, %ymm6, %ymm4  /* Mask 0110: update idx 1,2 (and 5,6) */
    /* Low lane (0-3) is now sorted ASC. High lane (4-7) has been partially processed
       but we will overwrite it with a DESC sort next. */


    /* ------------------------------------------------------------
     * STEP 2: Sort High 128-bit Lane (indices 4,5,6,7) DESCENDING
     * Network: (4,5)(6,7) -> (4,6)(5,7) -> (5,6)
     * Implemented by swapping Min/Max roles (or inverting blend masks).
     * We operate on the whole YMM; Low lane is temporarily scrambled
     * but will be fixed in the Merge phase.
     * ------------------------------------------------------------ */

    /* Stage 2.1: Stride 1 pairs (4,5) (6,7) -> Descending */
    vpermq  $0x4E, %ymm4, %ymm5
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0xAA, %ymm6, %ymm7, %ymm4  /* Mask 1010: even idx from MAX, odd from MIN */

    /* Stage 2.2: Stride 2 pairs (4,6) (5,7) -> Descending */
    vpermq  $0xB1, %ymm4, %ymm5
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0xCC, %ymm6, %ymm7, %ymm4  /* Mask 1100: idx 0,1 from MAX; 2,3 from MIN */

    /* Stage 2.3: Stride 1 pair (5,6) -> Descending */
    vpermq  $0xC9, %ymm4, %ymm5
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x99, %ymm6, %ymm7, %ymm4  /* Mask 1001: update idx 1,2 (5,6) with MAX/MIN swapped */
    /* Now: Lane 0 (0-3) ASC, Lane 1 (4-7) DESC. Bitonic sequence ready. */


    /* ------------------------------------------------------------
     * STEP 3: BITONIC MERGE 8 (ASCENDING)
     * Input: Bitonic sequence (Asc 0-3, Desc 4-7).
     * Stages: Stride 4 -> Stride 2 -> Stride 1.
     * ------------------------------------------------------------ */

    /* Merge Stage 1: Stride 4 (0,4) (1,5) (2,6) (3,7) */
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm5  /* Swap 128-bit halves: [4,5,6,7 | 0,1,2,3] */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x0F, %ymm7, %ymm6, %ymm4    /* Mask 00001111: Low 4 (0-3) from MIN, High 4 (4-7) from MAX */

    /* Merge Stage 2: Stride 2 (0,2) (1,3) (4,6) (5,7) */
    vpermq  $0xB1, %ymm4, %ymm5            /* Swap pairs per lane (0<->2, 1<->3) */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x33, %ymm7, %ymm6, %ymm4    /* Mask 0011: idx 0,1 from MIN; 2,3 from MAX */

    /* Merge Stage 3: Stride 1 (0,1) (2,3) (4,5) (6,7) */
    vpermq  $0x4E, %ymm4, %ymm5            /* Swap adjacent pairs per lane (0<->1, 2<->3) */
    vminpd  %ymm5, %ymm4, %ymm6
    vmaxpd  %ymm5, %ymm4, %ymm7
    vblendpd $0x55, %ymm7, %ymm6, %ymm4    /* Mask 0101: even idx from MIN, odd from MAX */

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm4, (%rsi)

    /* Advance to next chunk */
    addq $64, %rsi      /* 8 * 8 bytes = 64 bytes */
    subq $8, %rdi
    jnz .Lloop

.Ldone:
    ret

.size sort8, .-sort8
