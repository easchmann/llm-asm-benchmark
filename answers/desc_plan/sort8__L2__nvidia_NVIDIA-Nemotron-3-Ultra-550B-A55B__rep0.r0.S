.section .text
.align 16
.globl sort8
.type sort8,@function

/*
 * Macros for 4-element sort and bitonic merge using AVX2.
 * Registers used:
 *   ymm0, ymm1: primary data (caller-saved)
 *   ymm2-ymm5:  temporaries (caller-saved)
 *   xmm6, xmm7: temporaries for middle-element swap (caller-saved)
 */

/* Sort 4 packed int64 in a YMM register into ascending order.
 * Input: \reg (ymm0-ymm1)
 * Clobbers: ymm2-ymm5, xmm6-xmm7
 */
.macro SORT4_ASC reg
    vmovdqa   %ymm5, \reg              # save original
    vpermq    %ymm4, \reg, $0x4E       # swap qwords within each 128-bit lane
    vpcmpgtq  %ymm3, \reg, %ymm4       # mask = orig > swapped

    /* min = (orig & ~mask) | (swapped & mask) */
    vpandn    %ymm2, %ymm3, %ymm5
    vpand     %ymm4, %ymm3, %ymm4
    vpor      \reg, %ymm2, %ymm4       # \reg = min

    /* max = (orig & mask) | (swapped & ~mask) */
    vpand     %ymm2, %ymm3, %ymm5
    vpandn    %ymm4, %ymm3, %ymm4
    vpor      %ymm2, %ymm2, %ymm4      # %ymm2 = max

    /* Interleave min/max per lane: [min0,max0, min1,max1] */
    vextracti128 %xmm3, \reg, 0
    vextracti128 %xmm4, %ymm2, 0
    vpunpcklqdq %xmm3, %xmm3, %xmm4
    vextracti128 %xmm4, \reg, 1
    vextracti128 %xmm5, %ymm2, 1
    vpunpcklqdq %xmm4, %xmm4, %xmm5
    vinserti128 \reg, \reg, %xmm3, 0
    vinserti128 \reg, \reg, %xmm4, 1

    /* Cross-lane compare-swap (0<->2, 1<->3) */
    vperm2i128 %ymm4, \reg, \reg, $0x01   # swap 128-bit lanes
    vpcmpgtq   %ymm3, \reg, %ymm4
    vpandn     %ymm2, %ymm3, \reg
    vpand      %ymm4, %ymm3, %ymm4
    vpor       %ymm2, %ymm2, %ymm4        # %ymm2 = min_reg
    vpand      %ymm4, %ymm3, \reg
    vpandn     %ymm5, %ymm3, %ymm4
    vpor       %ymm4, %ymm4, %ymm5        # %ymm4 = max_reg
    vperm2i128 \reg, %ymm2, %ymm4, $0x20  # combine low lanes

    /* Middle compare-swap (1<->2) */
    vextracti128 %xmm3, \reg, 0          # [min02, min13]
    vextracti128 %xmm4, \reg, 1          # [max02, max13]
    vpunpckhqdq %xmm6, %xmm3, %xmm3      # [min13, min13]
    vpunpcklqdq %xmm7, %xmm4, %xmm4      # [max02, max02]
    vpcmpgtq    %xmm5, %xmm6, %xmm7      # mask = min13 > max02
    vpandn      %xmm2, %xmm5, %xmm6
    vpand       %xmm6, %xmm5, %xmm7
    vpor        %xmm2, %xmm2, %xmm6      # %xmm2 = min in low qword
    vpand       %xmm6, %xmm5, %xmm6
    vpandn      %xmm7, %xmm5, %xmm7
    vpor        %xmm6, %xmm6, %xmm7      # %xmm6 = max in low qword
    vpunpcklqdq %xmm3, %xmm3, %xmm2      # [min02, min]
    vpunpckhqdq %xmm4, %xmm6, %xmm4      # [max, max13]
    vinserti128 \reg, \reg, %xmm3, 0
    vinserti128 \reg, \reg, %xmm4, 1
.endm

/* Bitonic merge of 4 elements (already bitonic) in a YMM register.
 * Input: \reg holds bitonic sequence [min02, min13, max02, max13] or similar.
 * Clobbers: ymm2-ymm5, xmm6-xmm7
 */
.macro BITONIC_MERGE4 reg
    /* Cross-lane compare-swap (0<->2, 1<->3) */
    vperm2i128 %ymm4, \reg, \reg, $0x01
    vpcmpgtq   %ymm3, \reg, %ymm4
    vpandn     %ymm2, %ymm3, \reg
    vpand      %ymm4, %ymm3, %ymm4
    vpor       %ymm2, %ymm2, %ymm4        # %ymm2 = min_reg
    vpand      %ymm4, %ymm3, \reg
    vpandn     %ymm5, %ymm3, %ymm4
    vpor       %ymm4, %ymm4, %ymm5        # %ymm4 = max_reg
    vperm2i128 \reg, %ymm2, %ymm4, $0x20

    /* Middle compare-swap (1<->2) */
    vextracti128 %xmm3, \reg, 0
    vextracti128 %xmm4, \reg, 1
    vpunpckhqdq %xmm6, %xmm3, %xmm3
    vpunpcklqdq %xmm7, %xmm4, %xmm4
    vpcmpgtq    %xmm5, %xmm6, %xmm7
    vpandn      %xmm2, %xmm5, %xmm6
    vpand       %xmm6, %xmm5, %xmm7
    vpor        %xmm2, %xmm2, %xmm6
    vpand       %xmm6, %xmm5, %xmm6
    vpandn      %xmm7, %xmm5, %xmm7
    vpor        %xmm6, %xmm6, %xmm7
    vpunpcklqdq %xmm3, %xmm3, %xmm2
    vpunpckhqdq %xmm4, %xmm6, %xmm4
    vinserti128 \reg, \reg, %xmm3, 0
    vinserti128 \reg, \reg, %xmm4, 1
.endm

/* Cross-register compare-swap for 8-element bitonic merge first stage.
 * \lo  = ymm0 (elements 0-3), \hi = ymm1 (elements 4-7)
 * After: \lo holds 4 minima, \hi holds 4 maxima.
 * Clobbers: ymm2-ymm5
 */
.macro CROSS_SWAP8 lo hi
    vmovdqa  %ymm5, \lo
    vpcmpgtq %ymm2, \lo, \hi
    vpandn   %ymm3, %ymm2, \lo
    vpand    %ymm4, %ymm2, \hi
    vpor     \lo, %ymm3, %ymm4
    vpand    %ymm3, %ymm2, %ymm5
    vpandn   %ymm4, %ymm2, \hi
    vpor     \hi, %ymm3, %ymm4
.endm

/* Reverse 4 elements in a YMM register (ascending -> descending). */
.macro REVERSE4 reg
    vperm2i128 \reg, \reg, \reg, $0x01
    vpermq     \reg, \reg, $0x4E
.endm


sort8:
    pushq   %rbx                     # save callee-saved register
    movq    %rdi, %rbx               # rbx = n
    shrq    $3, %rbx                 # rbx = n/8 (number of groups)
    testq   %rbx, %rbx
    jz      .Ldone

.Loop:
    /* Load 8 elements (64 bytes) */
    vmovdqu (%rsi), %ymm0            # elements 0-3
    vmovdqu 32(%rsi), %ymm1          # elements 4-7

    /* Sort each half: ymm0 ascending, ymm1 ascending then reverse -> descending */
    SORT4_ASC %ymm0
    SORT4_ASC %ymm1
    REVERSE4  %ymm1

    /* Bitonic merge of 8 elements */
    CROSS_SWAP8 %ymm0, %ymm1         # Stage 1: cross-register compare-swap
    BITONIC_MERGE4 %ymm0             # Stage 2+3 on lower half
    BITONIC_MERGE4 %ymm1             # Stage 2+3 on upper half

    /* Store results */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi                # advance to next group (8 * 8 bytes)
    decq    %rbx
    jnz     .Loop

.Ldone:
    popq    %rbx
    vzeroupper                       # clean upper YMM state for caller
    ret

.size sort8, .-sort8
