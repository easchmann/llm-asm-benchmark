#include <linux/unistd.h>
#include <asm/asm-offsets.h>

/* Sorting network for 8 elements (Batcher's odd-even mergesort) */
/* NET[19][2] = { {0,1},{2,3},{4,5},{6,7},{0,2},{1,3},{4,6},{5,7}, */
/*                {1,2},{5,6},{0,4},{3,7},{1,5},{2,6},{1,4},{3,6}, */
/*                {2,4},{3,5},{3,4} }; */

.globl sort8
.type   sort8, @function
.align 32
sort8:
    /* System V AMD64 ABI: rdi = n (count), rsi = a (pointer) */
    /* n is a positive multiple of 8 */
    mov     %rdi, %rax
    shr     $3, %rax                 # rax = n / 8 (number of groups)
    test    %rax, %rax
    jle     .Lreturn

.Lgroup_loop:
    /* Load 8 longs (64 bytes) into ymm0 (v[0..3]) and ymm1 (v[4..7]) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* --- MACRO: COMPARE_SWAP(regA, laneA, regB, laneB) ---
     * Uses temps: ymm2 (bcastA), ymm3 (bcastB), ymm4 (min), ymm5 (max), ymm6 (scratch for vpermq).
     * Broadcasts laneA of regA to all lanes of ymm2.
     * Broadcasts laneB of regB to all lanes of ymm3.
     * Computes min/max into ymm4/ymm5.
     * Blends min into regA[laneA], max into regB[laneB].
     */

    /* Comparator 0: {0, 1} -> ymm0[0], ymm0[1] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2   # ymm2 = [ymm0.lo, ymm0.lo]
    vpermq     $0x00, %ymm2, %ymm2          # broadcast lane 0 -> all lanes
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm3   # ymm3 = [ymm0.lo, ymm0.lo]
    vpermq     $0x55, %ymm3, %ymm3          # broadcast lane 1 -> all lanes
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $1, %ymm4, %ymm0, %ymm0      # blend lane 0 (mask 1)
    vblendpd   $2, %ymm5, %ymm0, %ymm0      # blend lane 1 (mask 2)

    /* Comparator 1: {2, 3} -> ymm0[2], ymm0[3] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2   # ymm2 = [ymm0.hi, ymm0.hi]
    vpermq     $0x00, %ymm2, %ymm2          # broadcast lane 2 (hi lane 0)
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm3
    vpermq     $0x55, %ymm3, %ymm3          # broadcast lane 3 (hi lane 1)
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $4, %ymm4, %ymm0, %ymm0      # blend lane 2 (mask 4)
    vblendpd   $8, %ymm5, %ymm0, %ymm0      # blend lane 3 (mask 8)

    /* Comparator 2: {4, 5} -> ymm1[0], ymm1[1] */
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2
    vpermq     $0x00, %ymm2, %ymm2
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $1, %ymm4, %ymm1, %ymm1
    vblendpd   $2, %ymm5, %ymm1, %ymm1

    /* Comparator 3: {6, 7} -> ymm1[2], ymm1[3] */
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm2
    vpermq     $0x00, %ymm2, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $4, %ymm4, %ymm1, %ymm1
    vblendpd   $8, %ymm5, %ymm1, %ymm1

    /* Comparator 4: {0, 2} -> ymm0[0], ymm0[2] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x00, %ymm2, %ymm2          # broadcast lane 0
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast lane 2
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $1, %ymm4, %ymm0, %ymm0
    vblendpd   $4, %ymm5, %ymm0, %ymm0

    /* Comparator 5: {1, 3} -> ymm0[1], ymm0[3] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast lane 1
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm3
    vpermq     $0x55, %ymm3, %ymm3          # broadcast lane 3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm0, %ymm0
    vblendpd   $8, %ymm5, %ymm0, %ymm0

    /* Comparator 6: {4, 6} -> ymm1[0], ymm1[2] */
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2
    vpermq     $0x00, %ymm2, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $1, %ymm4, %ymm1, %ymm1
    vblendpd   $4, %ymm5, %ymm1, %ymm1

    /* Comparator 7: {5, 7} -> ymm1[1], ymm1[3] */
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2
    vpermq     $0x55, %ymm2, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm1, %ymm1
    vblendpd   $8, %ymm5, %ymm1, %ymm1

    /* Comparator 8: {1, 2} -> ymm0[1], ymm0[2] (cross 128-bit lane) */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast lane 1
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast lane 2
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm0, %ymm0
    vblendpd   $4, %ymm5, %ymm0, %ymm0

    /* Comparator 9: {5, 6} -> ymm1[1], ymm1[2] (cross 128-bit lane) */
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast lane 1
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast lane 2
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm1, %ymm1
    vblendpd   $4, %ymm5, %ymm1, %ymm1

    /* Comparator 10: {0, 4} -> ymm0[0], ymm1[0] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x00, %ymm2, %ymm2          # broadcast ymm0 lane 0
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 0
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $1, %ymm4, %ymm0, %ymm0
    vblendpd   $1, %ymm5, %ymm1, %ymm1

    /* Comparator 11: {3, 7} -> ymm0[3], ymm1[3] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 3
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3          # broadcast ymm1 lane 3
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $8, %ymm4, %ymm0, %ymm0
    vblendpd   $8, %ymm5, %ymm1, %ymm1

    /* Comparator 12: {1, 5} -> ymm0[1], ymm1[1] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 1
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3          # broadcast ymm1 lane 1
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm0, %ymm0
    vblendpd   $2, %ymm5, %ymm1, %ymm1

    /* Comparator 13: {2, 6} -> ymm0[2], ymm1[2] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x00, %ymm2, %ymm2          # broadcast ymm0 lane 2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 2
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $4, %ymm4, %ymm0, %ymm0
    vblendpd   $4, %ymm5, %ymm1, %ymm1

    /* Comparator 14: {1, 4} -> ymm0[1], ymm1[0] */
    vperm2f128 $0x00, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 1
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 0
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $2, %ymm4, %ymm0, %ymm0
    vblendpd   $1, %ymm5, %ymm1, %ymm1

    /* Comparator 15: {3, 6} -> ymm0[3], ymm1[2] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 3
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 2
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $8, %ymm4, %ymm0, %ymm0
    vblendpd   $4, %ymm5, %ymm1, %ymm1

    /* Comparator 16: {2, 4} -> ymm0[2], ymm1[0] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x00, %ymm2, %ymm2          # broadcast ymm0 lane 2
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 0
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $4, %ymm4, %ymm0, %ymm0
    vblendpd   $1, %ymm5, %ymm1, %ymm1

    /* Comparator 17: {3, 5} -> ymm0[3], ymm1[1] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 3
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x55, %ymm3, %ymm3          # broadcast ymm1 lane 1
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $8, %ymm4, %ymm0, %ymm0
    vblendpd   $2, %ymm5, %ymm1, %ymm1

    /* Comparator 18: {3, 4} -> ymm0[3], ymm1[0] */
    vperm2f128 $0x31, %ymm0, %ymm0, %ymm2
    vpermq     $0x55, %ymm2, %ymm2          # broadcast ymm0 lane 3
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm3
    vpermq     $0x00, %ymm3, %ymm3          # broadcast ymm1 lane 0
    vminpd     %ymm2, %ymm3, %ymm4
    vmaxpd     %ymm2, %ymm3, %ymm5
    vblendpd   $8, %ymm4, %ymm0, %ymm0
    vblendpd   $1, %ymm5, %ymm1, %ymm1

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance to next group */
    add     $64, %rsi
    dec     %rax
    jnz     .Lgroup_loop

.Lreturn:
    vzeroupper
    ret

.size sort8, .-sort8
