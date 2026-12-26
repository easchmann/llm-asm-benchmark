.section .text
.align 16
.globl sort8
.type sort8,@function

/*
 * Complete 8-element sorting network using AVX2.
 * Registers:
 *   ymm0, ymm1: primary data (elements 0-3 and 4-7)
 *   ymm2-ymm5: temporaries for 256-bit ops
 *   xmm6, xmm7: temporaries for 128-bit middle-element ops
 */

/* Compare-swap within 128-bit lanes (pairs 0-1, 2-3 in each register) */
.macro STAGE1 reg
    vmovdqa   \reg, %ymm2              # save original
    vpermq    $0x4E, \reg, %ymm3       # swap qwords within each 128-bit lane
    vpcmpgtq  %ymm2, %ymm3, %ymm4      # mask = orig > swapped

    /* min = (orig & ~mask) | (swapped & mask) */
    vpandn    %ymm4, %ymm2, %ymm5
    vpand     %ymm4, %ymm3, %ymm3
    vpor      %ymm5, %ymm3, \reg       # \reg = min

    /* max = (orig & mask) | (swapped & ~mask) */
    vpand     %ymm4, %ymm2, %ymm5
    vpandn    %ymm4, %ymm3, %ymm3
    vpor      %ymm5, %ymm3, %ymm2      # %ymm2 = max

    /* Interleave min/max per lane: [min0,max0, min1,max1] */
    vextracti128 $0, \reg, %xmm3
    vextracti128 $0, %ymm2, %xmm4
    vpunpcklqdq %xmm4, %xmm3, %xmm3
    vextracti128 $1, \reg, %xmm4
    vextracti128 $1, %ymm2, %xmm5
    vpunpcklqdq %xmm5, %xmm4, %xmm4
    vinserti128 $0, %xmm3, \reg, \reg
    vinserti128 $1, %xmm4, \reg, \reg
.endm

/* Compare-swap across 128-bit lanes (pairs 0-2, 1-3 in each register) */
.macro STAGE2 reg
    vperm2i128 $0x01, \reg, \reg, %ymm2   # swap 128-bit lanes
    vpcmpgtq   \reg, %ymm2, %ymm3
    vpandn     %ymm3, \reg, %ymm4
    vpand      %ymm3, %ymm2, %ymm2
    vpor       %ymm4, %ymm2, %ymm2        # %ymm2 = min
    vpand      %ymm3, \reg, %ymm4
    vpandn     %ymm3, %ymm2, %ymm5
    vpor       %ymm4, %ymm5, %ymm4        # %ymm4 = max
    vperm2i128 $0x20, %ymm2, %ymm4, \reg  # combine low lanes
.endm

/* Compare-swap middle two elements (1-2) in a register */
.macro STAGE3 reg
    vextracti128 $0, \reg, %xmm3          # [elem0, elem1]
    vextracti128 $1, \reg, %xmm4          # [elem2, elem3]
    vpunpckhqdq %xmm3, %xmm3, %xmm6       # [elem1, elem1]
    vpunpcklqdq %xmm4, %xmm4, %xmm7       # [elem2, elem2]
    vpcmpgtq    %xmm6, %xmm7, %xmm5       # mask = elem1 > elem2
    vpandn      %xmm5, %xmm6, %xmm2
    vpand       %xmm5, %xmm7, %xmm6
    vpor        %xmm2, %xmm6, %xmm2       # %xmm2 = min in low qword
    vpand       %xmm5, %xmm6, %xmm6
    vpandn      %xmm5, %xmm7, %xmm7
    vpor        %xmm6, %xmm7, %xmm6       # %xmm6 = max in low qword
    vpunpcklqdq %xmm2, %xmm3, %xmm3       # [elem0, min]
    vpunpckhqdq %xmm6, %xmm4, %xmm4       # [max, elem3]
    vinserti128 $0, %xmm3, \reg, \reg
    vinserti128 $1, %xmm4, \reg, \reg
.endm

/* Cross-register compare-swap (elements 0-4,1-5,2-6,3-7) */
.macro STAGE4 lo hi
    vmovdqa  \lo, %ymm2
    vpcmpgtq \lo, \hi, %ymm3
    vpandn   %ymm3, \lo, %ymm4
    vpand    %ymm3, \hi, %ymm5
    vpor     %ymm4, %ymm5, \lo
    vpand    %ymm3, %ymm2, %ymm4
    vpandn   %ymm3, \hi, %ymm5
    vpor     %ymm4, %ymm5, \hi
.endm

/* Cross-register compare-swap for elements 3 (of lo) and 0 (of hi) */
.macro STAGE6_CROSS lo hi
    /* Extract element 3 from lo (high qword of high 128-bit lane) */
    vextracti128 $1, \lo, %xmm3           # [elem2, elem3]
    vpunpckhqdq %xmm3, %xmm3, %xmm6       # [elem3, elem3]
    
    /* Extract element 0 from hi (low qword of low 128-bit lane) */
    vextracti128 $0, \hi, %xmm4           # [elem4, elem5]
    vpunpcklqdq %xmm4, %xmm4, %xmm7       # [elem4, elem4]
    
    /* Compare-swap */
    vpcmpgtq    %xmm6, %xmm7, %xmm5
    vpandn      %xmm5, %xmm6, %xmm2
    vpand       %xmm5, %xmm7, %xmm6
    vpor        %xmm2, %xmm6, %xmm2       # min in %xmm2
    vpand       %xmm5, %xmm6, %xmm6
    vpandn      %xmm5, %xmm7, %xmm7
    vpor        %xmm6, %xmm7, %xmm6       # max in %xmm6
    
    /* Put back element 3 into lo */
    vpunpcklqdq %xmm3, %xmm2, %xmm3       # [elem2, min]
    vinserti128 $1, %xmm3, \lo, \lo
    
    /* Put back element 0 into hi */
    vpunpckhqdq %xmm6, %xmm4, %xmm4       # [max, elem5]
    vinserti128 $0, %xmm4, \hi, \hi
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

    /* Full 8-element sorting network (6 stages) */
    
    /* Stage 1: within-lane pairs (0-1, 2-3) and (4-5, 6-7) */
    STAGE1 %ymm0
    STAGE1 %ymm1
    
    /* Stage 2: cross-lane pairs (0-2, 1-3) and (4-6, 5-7) */
    STAGE2 %ymm0
    STAGE2 %ymm1
    
    /* Stage 3: middle pairs (1-2) and (5-6) */
    STAGE3 %ymm0
    STAGE3 %ymm1
    
    /* Stage 4: cross-register pairs (0-4, 1-5, 2-6, 3-7) */
    STAGE4 %ymm0, %ymm1
    
    /* Stage 5: cross-lane pairs again (0-2, 1-3) and (4-6, 5-7) */
    STAGE2 %ymm0
    STAGE2 %ymm1
    
    /* Stage 6: final pairs (1-2), (3-4), (5-6) */
    STAGE3 %ymm0                     # (1-2) in lower half
    STAGE6_CROSS %ymm0, %ymm1        # (3-4) cross-register
    STAGE3 %ymm1                     # (5-6) in upper half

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
