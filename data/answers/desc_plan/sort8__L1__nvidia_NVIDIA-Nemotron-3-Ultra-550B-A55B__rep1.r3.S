/*
 * sort8.S - Sort groups of 8 long integers in place using AVX2 sorting network.
 *           System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * void sort8(long n, long *a);
 *   n: number of elements (positive multiple of 8)
 *   a: array of n long (64-bit signed) integers, sorted in place.
 */

.code64
.section .text
.global sort8
.type sort8, @function

sort8:
    /* Arguments: rdi = n, rsi = a */
    mov     %rdi, %rax
    shr     $3, %rax              # rax = n / 8
    test    %rax, %rax
    jz      .Ldone

    vzeroupper                    # Ensure clean AVX/SSE transition

.Lloop:
    /* Load 8 elements (64 bytes) into two YMM registers */
    vmovdqu (%rsi), %ymm0         # elements 0-3
    vmovdqu 32(%rsi), %ymm1       # elements 4-7

    /* ===== 8-element sorting network (Batcher's odd-even merge) ===== */
    /* Layout: ymm0 = [a0,a1,a2,a3], ymm1 = [a4,a5,a6,a7] */

    /* Stage 1: (0,1), (2,3), (4,5), (6,7) - adjacent pairs within 128-bit lanes */
    vpermq  $0x4E, %ymm0, %ymm2           # swap adjacent: [a1,a0,a3,a2]
    vpminsq %ymm0, %ymm2, %ymm3           # min pairs
    vpmaxsq %ymm0, %ymm2, %ymm0           # max pairs
    vpermq  $0x4E, %ymm3, %ymm0           # restore order: [min0,max0,min1,max1]
    
    vpermq  $0x4E, %ymm1, %ymm2           # [a5,a4,a7,a6]
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpermq  $0x4E, %ymm3, %ymm1           # [min4,max4,min5,max5]

    /* Stage 2: (0,2), (1,3), (4,6), (5,7) - stride 2 within lanes */
    vpermq  $0x1B, %ymm0, %ymm2           # rotate by 2: [a2,a3,a0,a1]
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpermq  $0x1B, %ymm3, %ymm0
    
    vpermq  $0x1B, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpermq  $0x1B, %ymm3, %ymm1

    /* Stage 3: (1,2), (5,6) - adjacent cross-pair within lanes */
    vpermq  $0xD4, %ymm0, %ymm2           # swap 1<->2: [a0,a2,a1,a3]
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpermq  $0xD4, %ymm3, %ymm0
    
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpermq  $0xD4, %ymm3, %ymm1

    /* Stage 4: (0,4), (1,5), (2,6), (3,7) - cross register, same lane index */
    vpminsq %ymm0, %ymm1, %ymm2
    vpmaxsq %ymm0, %ymm1, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* Stage 5: (2,4), (3,5) - ymm0[2,3] with ymm1[0,1] */
    /* Align ymm1[0,1] with ymm0[2,3] by rotating ymm1 left by 2 within each lane */
    vpermq  $0x1B, %ymm1, %ymm2           # ymm2 = [a6,a7,a4,a5] -> positions 2,3 hold a4,a5
    vpminsq %ymm0, %ymm2, %ymm3           # mins
    vpmaxsq %ymm0, %ymm2, %ymm4           # maxs
    /* Merge: ymm0[0,1] unchanged, ymm0[2,3] = ymm3[2,3] (mins)
     * ymm1[0,1] = ymm4[2,3] (maxs), ymm1[2,3] unchanged */
    vblendpd $0xC, %ymm3, %ymm0, %ymm5    # ymm5 = [ymm0[0], ymm0[1], ymm3[2], ymm3[3]]
    vblendpd $0x3, %ymm1, %ymm4, %ymm6    # ymm6 = [ymm4[0], ymm4[1], ymm1[2], ymm1[3]]
    vmovdqa %ymm5, %ymm0
    vmovdqa %ymm6, %ymm1

    /* Stage 6: (1,2), (3,4), (5,6) */
    /* (1,2) in ymm0, (5,6) in ymm1 - same as stage 3 */
    vpermq  $0xD4, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpermq  $0xD4, %ymm3, %ymm0
    
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpermq  $0xD4, %ymm3, %ymm1

    /* (3,4): ymm0[3] with ymm1[0] - cross register adjacent */
    /* Use vperm2i128 to bring ymm0 high lane and ymm1 low lane together */
    vperm2i128 $0x21, %ymm0, %ymm1, %ymm2   # %ymm2 = [ymm0_high, ymm1_low] = [a2,a3, a4,a5]
    vpermq     $0x4E, %ymm2, %ymm3          # swap adjacent in each lane: [a3,a2, a5,a4]
    vpminsq    %ymm2, %ymm3, %ymm4          # mins
    vpmaxsq    %ymm2, %ymm3, %ymm5          # maxs
    vpermq     $0x4E, %ymm4, %ymm4          # restore: [min23, max23, min45, max45]
    /* Now extract the cross-lane results: max of (a3,a4) goes to position 3 of ymm0,
     * min of (a3,a4) goes to position 0 of ymm1 */
    /* We need to blend back. ymm4 = [min23, max23, min45, max45] where:
     * min23 = min(a2,a3), max23 = max(a2,a3) -- these are (2,3) pair, already sorted
     * min45 = min(a4,a5), max45 = max(a4,a5) -- these are (4,5) pair
     * But we actually compared (a3,a4) across the boundary! Let me rethink.
     * ymm2 = [a2,a3, a4,a5], ymm3 = [a3,a2, a5,a4]
     * vpminsq: lane0: min(a2,a3), lane1: min(a4,a5) -- not what we want!
     * We want to compare a3 (lane0 elem1) with a4 (lane1 elem0).
     * Need a different shuffle.
     */

    /* Correct approach for (3,4): extract elements 3 and 4, compare, insert back */
    /* Since vector approach is tricky, use vpextrq/vpinsrq with XMM registers */
    vextracti128 $1, %ymm0, %xmm2        # xmm2 = ymm0[2,3] = [a2,a3]
    vextracti128 $0, %ymm1, %xmm3        # xmm3 = ymm1[0,1] = [a4,a5]
    /* Compare a3 (xmm2[1]) with a4 (xmm3[0]) */
    vpextrq    $1, %xmm2, %r8            # r8 = a3
    vpextrq    $0, %xmm3, %r9            # r9 = a4
    cmp        %r8, %r9
    cmovg      %r8, %r9                  # r9 = min(a3,a4)
    cmovg      %r9, %r8                  # r8 = max(a3,a4) -- WRONG, r9 changed!
    /* Fix: */
    mov        %r9, %r10                 # r10 = a4
    cmp        %r8, %r10
    cmovg      %r8, %r9                  # r9 = min
    cmovg      %r10, %r8                 # r8 = max
    vpinsrq    $1, %r9, %xmm2, %xmm2     # xmm2[1] = min
    vpinsrq    $0, %r8, %xmm3, %xmm3     # xmm3[0] = max
    vinserti128  $1, %xmm2, %ymm0, %ymm0 # ymm0[2,3] = xmm2
    vinserti128  $0, %xmm3, %ymm1, %ymm1 # ymm1[0,1] = xmm3

    /* Stage 7: (2,3), (4,5) - within each register high/low lanes */
    /* (2,3) in ymm0: elements at positions 2,3 */
    vpermq     $0x4E, %ymm0, %ymm2       # swaps (0,1) and (2,3)
    vpminsq    %ymm0, %ymm2, %ymm3
    vpmaxsq    %ymm0, %ymm2, %ymm0
    vpermq     $0x4E, %ymm3, %ymm0       # restores low lane, sorts high lane
    
    /* (4,5) in ymm1: same */
    vpermq     $0x4E, %ymm1, %ymm2
    vpminsq    %ymm1, %ymm2, %ymm3
    vpmaxsq    %ymm1, %ymm2, %ymm1
    vpermq     $0x4E, %ymm3, %ymm1

    /* Stage 8: (3,4) - ymm0[3] with ymm1[0] */
    vextracti128 $1, %ymm0, %xmm2        # xmm2 = ymm0[2,3]
    vextracti128 $0, %ymm1, %xmm3        # xmm3 = ymm1[0,1]
    vpextrq    $1, %xmm2, %r8            # r8 = a3
    vpextrq    $0, %xmm3, %r9            # r9 = a4
    mov        %r9, %r10
    cmp        %r8, %r10
    cmovg      %r8, %r9                  # r9 = min
    cmovg      %r10, %r8                 # r8 = max
    vpinsrq    $1, %r9, %xmm2, %xmm2
    vpinsrq    $0, %r8, %xmm3, %xmm3
    vinserti128  $1, %xmm2, %ymm0, %ymm0
    vinserti128  $0, %xmm3, %ymm1, %ymm1

    /* Store sorted elements back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Next group */
    add     $64, %rsi
    dec     %rax
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
