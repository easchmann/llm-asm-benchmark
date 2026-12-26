.globl sort8
.type   sort8, @function
.align 16
sort8:
    /* rdi = n (number of elements), rsi = a (pointer to array) */
    mov     %rdi, %rax
    shr     $3, %rax                 # rax = n/8 (number of groups of 8)
    test    %rax, %rax
    jle     .Lend

.Lgroup_loop:
    /* Load 8 elements (64 bytes) into two YMM registers */
    vmovdqu (%rsi), %ymm0            # ymm0 = v[0..3]
    vmovdqu 32(%rsi), %ymm1          # ymm1 = v[4..7]

    /* --- Comparator 0: {0, 1} ---
     * Swap lanes 0<->1 and 2<->3 within each 128-bit lane of ymm0.
     * Then min/max. */
    vmovdqa %ymm0, %ymm2
    vpermq  $0b01001110, %ymm0, %ymm2   # swap 0<->1, 2<->3 in each half
    vmaxpd  %ymm0, %ymm2, %ymm3         # max(orig, swapped)
    vminpd  %ymm0, %ymm2, %ymm0         # min(orig, swapped) -> ymm0

    /* --- Comparator 1: {2, 3} --- already handled by same permute above */

    /* --- Comparator 2: {4, 5} ---
     * Same for ymm1 (elements 4..7). */
    vmovdqa %ymm1, %ymm2
    vpermq  $0b01001110, %ymm1, %ymm2
    vmaxpd  %ymm1, %ymm2, %ymm3
    vminpd  %ymm1, %ymm2, %ymm1         # ymm1 sorted pairs (4,5) (6,7)

    /* --- Comparator 3: {6, 7} --- already handled */

    /* --- Comparator 4: {0, 2} ---
     * Swap lanes 0<->2 and 1<->3 within each 128-bit lane of ymm0. */
    vpermq  $0b10110001, %ymm0, %ymm2   # swap 0<->2, 1<->3 in each half
    vmaxpd  %ymm0, %ymm2, %ymm3
    vminpd  %ymm0, %ymm2, %ymm0         # ymm0 updated

    /* --- Comparator 5: {1, 3} --- already handled */

    /* --- Comparator 6: {4, 6} ---
     * Same for ymm1. */
    vpermq  $0b10110001, %ymm1, %ymm2
    vmaxpd  %ymm1, %ymm2, %ymm3
    vminpd  %ymm1, %ymm2, %ymm1         # ymm1 updated

    /* --- Comparator 7: {5, 7} --- already handled */

    /* --- Comparator 8: {1, 2} (cross-lane in ymm0: lane1 vs lane2) ---
     * vperm2f128 $1 swaps the two 128-bit halves.
     * After swap: ymm2[0]=old[2], ymm2[1]=old[3], ymm2[2]=old[0], ymm2[3]=old[1]
     * We want to compare ymm0[1] with ymm0[2] = ymm2[0]. */
    vperm2f128 $1, %ymm0, %ymm0, %ymm2   # ymm2 = [lane2,3, lane0,1]
    /* Build vector with ymm0[1] and ymm2[0] (which is orig[2]) in lanes 0,1 for compare */
    vblendpd $0b0110, %ymm2, %ymm0, %ymm3  # ymm3[0]=ymm0[1], ymm3[1]=ymm2[0]
    vmaxpd  %ymm3, %ymm0, %ymm4            # max in ymm4
    vminpd  %ymm3, %ymm0, %ymm5            # min in ymm5
    /* Write back: lane1 of ymm0 <- ymm4[0], lane2 of ymm0 (ymm2[0]) <- ymm5[1] */
    vblendpd $0b1101, %ymm0, %ymm4, %ymm0  # ymm0[1] = ymm4[0]
    vblendpd $0b1101, %ymm2, %ymm5, %ymm2  # ymm2[0] = ymm5[1]
    vperm2f128 $1, %ymm2, %ymm0, %ymm0     # restore order: ymm0 = [ymm2.lo, ymm0.hi] -> [new2,3, new0,1]? Wait.
    /* vperm2f128 $1, src1, src2, dest -> dest[127:0]=src2[255:128], dest[255:128]=src1[127:0]
     * We have ymm0 (modified lane1) and ymm2 (modified lane0 which is orig lane2).
     * We want final ymm0 = [ymm0[0], new_ymm0[1], new_ymm2[0], ymm0[3], ymm0[4], ymm0[5], ymm0[6], ymm0[7]]
     * Current ymm0: lanes 0,1(low),2,3(high) -> [0, new1, 2, 3]
     * Current ymm2: lanes 0,1(low),2,3(high) -> [new2, 3, 0, 1] (since ymm2 was swapped halves of orig)
     * Wait, ymm2 currently holds [new_lane2, orig_lane3, orig_lane0, orig_lane1].
     * We modified ymm2[0] (which corresponds to final lane2).
     * We modified ymm0[1] (which corresponds to final lane1).
     * Final ymm0 low 128: [ymm0[0], ymm0[1], ymm2[0], ymm2[1]]
     * Final ymm0 high 128: [ymm0[4], ymm0[5], ymm0[6], ymm0[7]] (unchanged)
     * vperm2f128 $0x20 (src1=ymm2, src2=ymm0) -> dest[127:0]=ymm0[127:0], dest[255:128]=ymm2[127:0].
     * This gives low=ymm0.low ([0, new1, 2, 3]), high=ymm2.low ([new2, 3, ...]). Wrong.
     * vperm2f128 $0x31 (src1=ymm0, src2=ymm2) -> dest.low = ymm2.high ([orig0, orig1]), dest.high = ymm0.high ([4,5,6,7]). Wrong.
     * We need to combine low half of ymm0 (lanes 0,1) with low half of ymm2 (lanes 0,1) for the new low half.
     * And high half of ymm0 (lanes 4,5,6,7) for new high half.
     * vinsertf128? Or blend?
     * vperm2f128 $0x20, %ymm2, %ymm0, %ymm0 -> low=ymm0.low, high=ymm2.low. ymm2.low = [new2, orig3]. This works for low half!
     * High half becomes [new2, orig3, ...] wait. ymm2.low is lanes 0,1 of ymm2. ymm2 = [new2, orig3, orig0, orig1].
     * So ymm2.low = [new2, orig3].
     * Result: low=[0, new1, 2, 3] (wait, ymm0.low is [0, new1, 2, 3]? No, ymm0.low is lanes 0,1. ymm0[2] is in high half).
     * YMM lanes: 0,1,2,3. Low 128: lanes 0,1. High 128: lanes 2,3.
     * ymm0 currently: Low=[lane0, new_lane1], High=[lane2, lane3].
     * ymm2 currently: Low=[new_lane2, lane3], High=[lane0, lane1].
     * We want result Low = [lane0, new_lane1, new_lane2, lane3].
     * This is exactly vperm2f128 $0x20, %ymm2, %ymm0, %ymm0?
     * $0x20: dest[127:0] = src2[127:0] (ymm0.low = [lane0, new_lane1]).
     * dest[255:128] = src1[127:0] (ymm2.low = [new_lane2, lane3]).
     * Result: [lane0, new_lane1, new_lane2, lane3]. Correct.
     * High 128 bits (lanes 4-7) come from ymm0.high (unchanged). Correct. */
    vperm2f128 $0x20, %ymm2, %ymm0, %ymm0  # Combine low halves

    /* --- Comparator 9: {5, 6} (cross-lane in ymm1: lane1 vs lane2) ---
     * Same logic as comparator 8 but for ymm1. */
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vblendpd $0b0110, %ymm2, %ymm1, %ymm3
    vmaxpd  %ymm3, %ymm1, %ymm4
    vminpd  %ymm3, %ymm1, %ymm5
    vblendpd $0b1101, %ymm1, %ymm4, %ymm1
    vblendpd $0b1101, %ymm2, %ymm5, %ymm2
    vperm2f128 $0x20, %ymm2, %ymm1, %ymm1  # Combine low halves

    /* --- Comparator 10: {0, 4} (ymm0[0] vs ymm1[0]) ---
     * vperm2f128 $0x20: low = src2.low (ymm1.low=[4,5]), high = src1.low (ymm0.low=[0,1]) -> [4,5,0,1].
     * We want to compare lane 0 of ymm0 (ymm0[0]) with lane 0 of ymm1 (ymm1[0]).
     * In the mixed reg [4,5,0,1], ymm1[0] is at index 0, ymm0[0] is at index 2.
     * This is messy. Better: vperm2f128 $0x20, %ymm0, %ymm1, %ymm2 -> [ymm1.low, ymm0.low] = [4,5,0,1].
     * Then vpermq to align lanes 0 and 2? Or use blend.
     * Standard way: Compare corresponding lanes of low halves.
     * vperm2f128 $0x20, %ymm0, %ymm1, %ymm2  # ymm2 = [ymm1[0], ymm1[1], ymm0[0], ymm0[1]]
     * vmaxpd %ymm2, %ymm0, %ymm3  # compares ymm0[i] with ymm2[i].
     * ymm0[0] vs ymm2[0]=ymm1[0] -> Good.
     * ymm0[1] vs ymm2[1]=ymm1[1] -> Compares 1 vs 5 (Wrong, we only want 0 vs 4).
     * ymm0[2] vs ymm2[2]=ymm0[0] -> Compares 2 vs 0 (Wrong).
     * We need to mask/blend. Since we only have 19 comparators, doing scalar or masked is fine.
     * But we can use vblendvpd or just operate on the whole vector and blend back only the changed lane.
     * However, vmaxpd/vminpd modify all lanes.
     * Let's use vperm2f128 to bring the target lanes to same position, compare, blend back.
     * Target: ymm0[0] and ymm1[0].
     * vperm2f128 $0x20, %ymm0, %ymm1, %ymm2  # ymm2 = [ymm1.lo, ymm0.lo] = [v4, v5, v0, v1]
     * Now ymm2[2] = v0, ymm2[0] = v4.
     * We want to compare v0 (ymm0[0]) and v4 (ymm1[0]).
     * We can shuffle ymm2 to bring v4 to lane 0. vpermq $0b00000000? No, vpermq works within 128-bit lanes.
     * ymm2 low 128: [v4, v5]. High 128: [v0, v1].
     * vperm2f128 $0x31, %ymm0, %ymm1, %ymm3 -> ymm3 = [ymm0.hi, ymm1.hi] = [v2, v3, v6, v7].
     * This is getting complicated with 19 steps.
     * Alternative: Load the network into registers and use a loop? No, unrolled is better.
     * Let's stick to the "compare all, blend one" approach but be careful with indices.
     * For {0,4}: Compare ymm0 and ymm1 directly? They are in different regs.
     * vmaxpd %ymm1, %ymm0, %ymm3 -> ymm3[i] = max(ymm0[i], ymm1[i]).
     * This compares 0vs4, 1vs5, 2vs6, 3vs7.
     * We ONLY want 0vs4. The others (1vs5, 2vs6, 3vs7) are comparators 12, 13, 11 later.
     * If we do it now, we mess up the order.
     * So we MUST isolate the lanes.
     * Isolate lane 0: vpermq/shuffle to broadcast lane 0.
     * vperm2f128 $0x20, %ymm0, %ymm1, %ymm2 -> [ymm1.lo, ymm0.lo].
     * vpermq $0b00000000, %ymm2, %ymm2 -> Broadcast low qword of each 128-bit lane.
     * Low 128 of ymm2 is [v4, v5]. Low qword is v4. Broadcast -> [v4, v4].
     * High 128 of ymm2 is [v0, v1]. Low qword is v0. Broadcast -> [v0, v0].
     * So %ymm2 becomes [v4, v4, v0, v0].
     * Now vmaxpd %ymm2, %ymm0, %ymm3:
     * Lane 0: max(v0, v4) -> Correct for v0.
     * Lane 1: max(v1, v4) -> Wrong.
     * Lane 2: max(v2, v0) -> Wrong.
     * Lane 3: max(v3, v0) -> Wrong.
     * Lane 4: max(v4, v4) -> v4.
     * ...
     * We only care about lane 0 of ymm0 and lane 0 of ymm1.
     * Result in ymm3[0] = max(v0,v4). ymm3[4] (ymm1[0] in ymm1 indexing? No, ymm0 indexing).
     * ymm3 lanes: 0,1,2,3 (ymm0), 4,5,6,7 (ymm1? No, ymm3 is one register).
     * ymm0 has 4 lanes. ymm1 has 4 lanes.
     * We are comparing %ymm2 (4 lanes) with %ymm0 (4 lanes). Result in %ymm3 (4 lanes).
     * This only updates ymm0 lanes.
     * ymm3[0] = max(v0, v4). This is the new v0.
     * ymm3[1] = max(v1, v4). Garbage.
     * We need to update ymm1[0] with min(v0, v4).
     * vminpd %ymm2, %ymm0, %ymm4 -> ymm4[0] = min(v0, v4).
     * Now blend ymm3[0] into ymm0[0]. vblendpd $0b1110, %ymm0, %ymm3, %ymm0 (keep 1,2,3 from ymm0, take 0 from ymm3).
     * For ymm1: we need to put ymm4[0] into ymm1[0].
     * But ymm4 is result of ymm0 op. ymm4[0] = min(v0,v4). ymm4[2] = min(v2, v0).
     * We need min(v0,v4) into ymm1 lane 0.
     * We can vperm2f128 $0x31, %ymm1, %ymm4, %ymm1? No.
     * vinsertf128? vperm2f128 $0x00, %ymm4, %ymm1, %ymm1 -> low=ymm1.low, high=ymm4.low. No.
     * vblendpd on ymm1? We need a register with min(v0,v4) in lane 0 of ymm1's low half.
     * ymm4 low half is [min(v0,v4), max(v1,v4)].
     * vperm2f128 $0x20, %ymm4, %ymm1, %ymm5 -> ymm5 = [ymm1.lo, ymm4.lo] = [v4, v5, min, max].
     * vblendpd $0b1110, %ymm1, %ymm5, %ymm1? No, ymm5 is [v4, v5, min, max]. We want ymm1[0]=min.
     * This is extremely register pressure heavy and instruction heavy.
     
     * BETTER APPROACH: Use General Purpose Registers for the cross-lane comparators?
     * 19 comparators. 8 intra-yymm (0,1,2,3,4,5,6,7), 11 cross (8..18).
     * Actually, 0,1,2,3 are intra-yymm0/1 pairs. 4,5,6,7 are intra-yymm0/1 strided.
     * 8,9 are cross-lane intra-yymm (1vs2, 5vs6).
     * 10,11,12,13,14,15,16,17,18 are cross-yymm (0vs4, 3vs7, 1vs5, 2vs6, 1vs4, 3vs6, 2vs4, 3vs5, 3vs4).
     * 9 cross-yymm comparators.
     * Maybe just spill to stack / use GPRs for the cross-yymm ones?
     * vmovq %xmm0, %rax (lane 0), vmovq %xmm1, %rbx (lane 0), cmp, cmov, vmovq back.
     * 9 comparators * ~6 instructions = 54 instructions. Acceptable.
     * But the problem says "You may use SSE2, AVX and AVX2".
     * Let's try to do it cleanly with AVX2 vperm/blend.
     
     * Let's define a macro for cross-yymm compare-swap (lane i of ymm0 vs lane j of ymm1).
     * Inputs: ymm0, ymm1, i, j.
     * 1. Extract lane i from ymm0 to GPR? vmovq %xmm0, %rax (if i<2) or vpextrq.
     * 2. Extract lane j from ymm1 to GPR.
     * 3. CMP/SWAP in GPR.
     * 4. Insert back. vmovq %rax, %xmm0 / vinserti128 / vmovdqa.
     * This breaks the YMM flow but is correct and simple.
     * However, vmovq from xmm to gpr is slow (store-forward? no, movd). vpextrq is better.
     * Actually, since we have 16 YMM regs, we can keep data in YMM.
     
     * Let's re-examine the "Compare all, blend one" for cross-yymm.
     * Comparator 10: {0, 4}. ymm0[0] vs ymm1[0].
     * vperm2f128 $0x20, %ymm0, %ymm1, %ymm2  # ymm2 = [ymm1.lo, ymm0.lo] = [v4, v5, v0, v1]
     * We want to compare ymm0[0] (v0) with ymm1[0] (v4).
     * In ymm2, v4 is at index 0, v0 is at index 2.
     * vpermq $0b10101010, %ymm2, %ymm3  # Swap 0<->2, 1<->3 in each 128-bit lane.
     * ymm2 low: [v4, v5] -> [v5, v4]. High: [v0, v1] -> [v1, v0].
     * ymm3 = [v5, v4, v1, v0].
     * Now compare ymm0 ([v0, v1, v2, v3]) with ymm3 ([v5, v4, v1, v0]).
     * Lane 0: v0 vs v5 (Wrong).
     * Lane 2: v2 vs v1 (Wrong).
     
     * What if we align them in the same 128-bit lane?
     * vperm2f128 $0x20, %ymm0, %ymm1, %ymm2  # [v4, v5, v0, v1]
     * vperm2f128 $0x31, %ymm0, %ymm1, %ymm3  # [v2, v3, v6, v7]
     * Not helping.
     
     * Let's use VPERMD / VPERMQ to shuffle lanes within the 256-bit register arbitrarily? VPERMD is 32-bit. VPERMQ is 64-bit but only within 128-bit lanes.
     * VPERM2I128 (vperm2f128) moves 128-bit chunks.
     * We can move lane 0 of ymm1 to lane 0 of a temp reg.
     * vperm2f128 $0x00, %ymm1, %ymm1, %ymm2 -> ymm2 = [ymm1.lo, ymm1.lo] = [v4, v5, v4, v5].
     * vpermq $0b00000000, %ymm2, %ymm2 -> Broadcast lane 0 of each half -> [v4, v4, v4, v4].
     * Now vmaxpd %ymm2, %ymm0, %ymm3 -> ymm3[i] = max(ymm0[i], v4).
     * Lane 0: max(v0, v4) -> Correct.
     * Lane 1: max(v1, v4) -> Wrong.
     * Lane 2: max(v2, v4) -> Wrong.
     * Lane 3: max(v3, v4) -> Wrong.
     * vminpd %ymm2, %ymm0, %ymm4 -> ymm4[0] = min(v0, v4).
     * Blend lane 0 into ymm0: vblendpd $0b1110, %ymm0, %ymm3, %ymm0. (Mask 0xE = 1110, take from ymm3 for bit 0).
     * Now for ymm1: we need to update lane 0 with min(v0, v4) which is in ymm4[0].
     * We have ymm4 = [min(v0,v4), min(v1,v4), min(v2,v4), min(v3,v4)].
     * We want ymm1[0] = ymm4[0].
     * vperm2f128 $0x00, %ymm4, %ymm4, %ymm5 -> [ymm4.lo, ymm4.lo] = [min, min(v1,v4), min, min(v1,v4)].
     * vpermq $0b00000000, %ymm5, %ymm5 -> [min, min, min, min].
     * vblendpd $0b1110, %ymm1, %ymm5, %ymm1. (Take lane 0 from ymm5).
     * This works! Cost: ~6 instructions per cross-yymm comparator. 9 * 6 = 54 insns. Plus 10 intra. Total ~64 insns per group. Fast enough.
     
     * Let's verify lanes for vblendpd. Imm8 bits correspond to 64-bit lanes (4 lanes in 256-bit).
     * Bit 0 = lane 0. Bit 1 = lane 1. Bit 2 = lane 2. Bit 3 = lane 3.
     * vblendpd mask: 1 = take from src2, 0 = take from src1.
     * We want to replace lane 0 of ymm0 (src1) with lane 0 of ymm3 (src2). Mask bit 0 = 1. Others 0. Mask = 0b0001 = 1.
     * Wait, AT&T syntax: vblendpd mask, src2, src1, dest. dest = (mask & src2) | (~mask & src1).
     * So mask=1 -> dest[0]=src2[0], dest[1]=src1[1]...
     * Correct.
     
     * For ymm1 update: vblendpd $1, %ymm5, %ymm1, %ymm1. (ymm5 has min in all lanes).
     
     * This seems robust. Let's write the whole thing using this pattern for cross-yymm.
     * For intra-yymm (within ymm0 or ymm1), we can use vpermq + vmaxpd/vminpd on whole vector (since the network pairs lanes that are permutable within 128-bit lanes).
     * Check NET:
     * 0: {0,1} -> lanes 0,1 (same 128-bit lane). vpermq $0b01001110 (swap 0<->1, 2<->3). Good.
     * 1: {2,3} -> lanes 2,3 (same 128-bit lane). Handled by same permute.
     * 2: {4,5} -> ymm1 lanes 0,1. Same.
     * 3: {6,7} -> ymm1 lanes 2,3. Same.
     * 4: {0,2} -> lanes 0,2 (same 128-bit lane? No. Lanes 0,1 are low 128. Lanes 2,3 are high 128.
     * Lane 0 (index 0) and Lane 2 (index 2) are in DIFFERENT 128-bit lanes.
     * vpermq ONLY swaps within 128-bit lanes.
     * So {0,2} crosses 128-bit boundary!
     * {1,3} crosses 128-bit boundary.
     * {4,6} crosses 128-bit boundary.
     * {5,7} crosses 128-bit boundary.
     
     * My previous code used vpermq $0b10001000 (which is 0x88 = 1000 1000).
     * vpermq control bits: 2 bits per qword destination.
     * Dest lane 0 <- Src lane control[1:0].
     * $0b10001000 = 10 00 10 00.
     * Dest 0 <- Src 2. Dest 1 <- Src 0. Dest 2 <- Src 2? Wait.
     * vpermq: "Permute 64-bit integers in each 128-bit lane".
     * Low 128 (lanes 0,1): Control bits 0,1 (for dest 0) and 2,3 (for dest 1).
     * High 128 (lanes 2,3): Control bits 4,5 (dest 2) and 6,7 (dest 3).
     * Imm8 = 0b10001000.
     * Low 128 control: 0b1000 -> Dest0=Src2(Invalid, only 0,1), Dest1=Src0.
     * Wait, vpermq indexes are 0,1 within the 128-bit lane.
     * So for low lane, valid indices are 0,1. Control 2 (10b) is invalid? No, Intel says "Selects one of four 64-bit values". Indices 0..3? No, "in each 128-bit lane". Lane has 2 qwords. Indices 0,1.
     * Wait, vpermq (VEX.256) "Permute 64-bit integers in each 128-bit lane".
     * Each 128-bit lane has 2 qwords. Indices 0, 1.
     * Control is 2 bits per qword. 4 qwords -> 8 bits.
     * Bits 1:0 -> Dest 0 source index (0 or 1).
     * Bits 3:2 -> Dest 1 source index (0 or 1).
     * Bits 5:4 -> Dest 2 source index (0 or 1) -- this is lane 0 of high 128 (global lane 2).
     * Bits 7:6 -> Dest 3 source index (0 or 1) -- global lane 3.
     * So vpermq CANNOT move data between low and high 128-bit lanes.
     * My previous code for comparator 4 ({0,2}) used vpermq $0b10001000.
     * Low 128 control: 0b1000 -> Dest0 src=2 (Invalid!), Dest1 src=0.
     * High 128 control: 0b1000 -> Dest2 src=2 (Invalid), Dest3 src=0.
     * This instruction is UNDEFINED/WRONG for crossing lanes.
     * The hardware might treat index 2 as 0 (mod 2)? Or 2? Usually wraps or faults.
     * This explains the "wrong" results.
     
     * CORRECT way to swap lanes across 128-bit boundary (e.g. 0<->2, 1<->3):
     * vperm2f128 $0x01, %ymm0, %ymm0, %ymm2  # Swap 128-bit halves. ymm2 = [hi, lo] = [lane2,3, lane0,1].
     * Now lane 0 of ymm2 is old lane 2. Lane 2 of ymm2 is old lane 0.
     * Lane 1 of ymm2 is old lane 3. Lane 3 of ymm2 is old lane 1.
     * We want to compare ymm0[0] with ymm0[2] (now ymm2[0]).
     * And ymm0[1] with ymm0[3] (now ymm2[1]).
     * So we can vmaxpd %ymm2, %ymm0, %ymm3 -> compares [0vs2, 1vs3, 2vs0, 3vs1].
     * vminpd %ymm2, %ymm0, %ymm0 -> ymm0 gets mins.
     * ymm3 gets maxs.
     * But we need to put maxs back to correct lanes.
     * ymm3[0] = max(0,2) -> belongs to lane 2.
     * ymm3[1] = max(1,3) -> belongs to lane 3.
     * ymm3[2] = max(2,0) = max(0,2) -> belongs to lane 0.
     * ymm3[3] = max(3,1) = max(1,3) -> belongs to lane 1.
     * ymm0[0] = min(0,2) -> correct for lane 0.
     * ymm0[1] = min(1,3) -> correct for lane 1.
     * ymm0[2] = min(2,0) -> correct for lane 2.
     * ymm0[3] = min(3,1) -> correct for lane 3.
     * So ymm0 is correct for mins.
     * For maxs: we need to swap halves of ymm3 to put them back.
     * vperm2f128 $0x01, %ymm3, %ymm3, %ymm3 -> swaps halves.
     * Now ymm3[0] = old ymm3[2] = max(0,2) -> lane 0? No, max(0,2) belongs to lane 2.
     * Wait.
     * Original: ymm0 = [a0, a1, a2, a3].
     * ymm2 = vperm2f128(1) = [a2, a3, a0, a1].
     * vmaxpd(ymm0, ymm2) = [max(a0,a2), max(a1,a3), max(a2,a0), max(a3,a1)] = [M02, M13, M02, M13].
     * vminpd(ymm0, ymm2) = [m02, m13, m02, m13].
     * ymm0 <- min = [m02, m13, m02, m13].
     * We want final ymm0 = [m02, m13, M02, M13] (sorted: min in lower index).
     * Current ymm0 = [m02, m13, m02, m13].
     * ymm3 (max) = [M02, M13, M02, M13].
     * We need to take high half of ymm3 (M02, M13) and put into high half of ymm0.
     * vperm2f128 $0x31, %ymm3, %ymm0, %ymm0?
     * $0x31: dest.low = src2.high (ymm0.high = m02, m13), dest.high = src1.high (ymm3.high = M02, M13).
     * Result: [m02, m13, M02, M13]. PERFECT.
     
     * So Comparator 4 ({0,2}) and 5 ({1,3}) together:
     * vperm2f128 $1, %ymm0, %ymm0, %ymm2
     * vmaxpd %ymm2, %ymm0, %ymm3
     * vminpd %ymm2, %ymm0, %ymm0
     * vperm2f128 $0x31, %ymm3, %ymm0, %ymm0
     
     * Comparator 6,7 ({4,6}, {5,7}) on ymm1: Same.
     
     * Comparator 8 ({1,2}): Lane 1 (low half) vs Lane 2 (high half).
     * This is adjacent lanes across boundary.
     * ymm0 = [a0, a1, a2, a3].
     * Want to sort a1, a2.
     * vperm2f128 $1, %ymm0, %ymm0, %ymm2 -> [a2, a3, a0, a1].
     * Now a1 is at ymm2[3] (high half lane 1). a2 is at ymm2[0] (low half lane 0).
     * Not aligned.
     * vpermq? No.
     * vblendpd / vperm2f128 combination used in previous attempt was close.
     * vperm2f128 $1, %ymm0, %ymm0, %ymm2  # ymm2 = [a2, a3, a0, a1]
     * We want to compare ymm0[1] (a1) and ymm2[0] (a2).
     * vblendpd $0b0110, %ymm2, %ymm0, %ymm3 -> ymm3 = [ymm0[0], ymm2[1]? No.
     * vblendpd mask selects per 64-bit lane (4 lanes).
     * Mask bits: 0:ymm0[0], 1:ymm0[1], 2:ymm0[2], 3:ymm0[3].
     * src2 = %ymm2, src1 = %ymm0.
     * vblendpd $0b0110 (0110b = 6), %ymm2, %ymm0, %ymm3.
     * Bit 0 (0): ymm3[0] = ymm0[0] (a0).
     * Bit 1 (1): ymm3[1] = ymm2[1] (a3).
     * Bit 2 (1): ymm3[2] = ymm2[2] (a0).
     * Bit 3 (0): ymm3[3] = ymm0[3] (a3).
     * This gives [a0, a3, a0, a3]. Not what we want.
     
     * We want a vector with a1 and a2 in same lane positions to use vmaxpd/vminpd.
     * e.g. put a1 in lane 0, a2 in lane 0 of another reg? No, vmaxpd is lane-wise.
     * We need a1 and a2 in lane X of two registers.
     * Or a1 in lane 0 of reg A, a2 in lane 0 of reg B. Then vmaxpd A, B -> lane 0 has max.
     * But vmaxpd operates on all lanes.
     
     * Let's use the "Broadcast and Blend" method for ALL cross-lane comparators (including intra-yymm cross-128).
     * It's uniform and correct.
     * Cost: ~6 insns per comparator. 19 comparators * 6 = 114 insns.
     * Loop overhead negligible. n/8 groups. For n=800, 100 groups. 11k insns. Very fast.
     
     * Macro: COMPARE_SWAP(regA, laneA, regB, laneB, tmp1, tmp2, tmp3, tmp4)
     * regA, regB are YMM regs (ymm0, ymm1).
     * laneA, laneB 0..3.
     * 1. Broadcast laneA of regA to tmp1 (all 4 lanes).
     * 2. Broadcast laneB of regB to tmp2.
     * 3. vmaxpd tmp1, tmp2, tmp3  (actually compare regA with tmp2? No).
     * Better:
     * We want to update regA[laneA] and regB[laneB].
     * Let valA = regA[laneA], valB = regB[laneB].
     * NewA = min(valA, valB), NewB = max(valA, valB).
     * Step 1: Get valA broadcasted. vperm2f128/ vpermq to bring laneA to lane0 of low 128, then vpermq broadcast.
     * Step 2: Get valB broadcasted.
     * Step 3: vminpd broadcastA, broadcastB -> tmpMin (all lanes = min).
     * Step 4: vmaxpd broadcastA, broadcastB -> tmpMax (all lanes = max).
     * Step 5: Blend tmpMin into regA at laneA.
     * Step 6: Blend tmpMax into regB at laneB.
     
     * How to broadcast lane X of YMM reg to all lanes?
     * Lane X: 0,1 (low 128), 2,3 (high 128).
     * vperm2f128 $0x00, %ymm, %ymm, %tmp -> duplicates low 128 to high. [lo, lo].
     * vperm2f128 $0x31, %ymm, %ymm, %tmp -> duplicates high 128 to low. [hi, hi].
     * Then vpermq $0 (broadcast lane 0) or $0b01010101 (broadcast lane 1) within each 128.
     * Actually vpermq $0b00000000 broadcasts lane 0 of each 128-bit lane.
     * vpermq $0b01010101 broadcasts lane 1.
     * So:
     * If lane < 2: vperm2f128 $0x00, reg, reg, tmp (tmp = [lo, lo]). Then vpermq $(lane==0?0:0x55), tmp, tmp.
     * If lane >= 2: vperm2f128 $0x31, reg, reg, tmp (tmp = [hi, hi]). Then vpermq $((lane-2)==0?0:0x55), tmp, tmp.
     * This takes 2 instructions to broadcast.
     
     * Then vminpd, vmaxpd (2 insns).
     * Then blend into regA (1 insn), blend into regB (1 insn).
     * Total 6 insns per comparator. Perfect.
     
     * Registers: ymm0, ymm1 (data). ymm2..ymm15 available (14 regs).
     * Need 4 temps per comparator? Can reuse.
     * ymm2: broadcastA. ymm3: broadcastB. ymm4: min. ymm5: max.
     * Or ymm2: broadcastA. vminpd ymm2, broadcastB, ymm3 (min). vmaxpd ymm2, broadcastB, ymm4 (max).
     * Then blend.
     * So 3 temps (ymm2, ymm3, ymm4).
     
     * Let's write the helper macro in assembly (as comments) and expand.
     
     * Broadcast Macro: BCAST(src_reg, lane, dst_reg, tmp_reg)
     * Actually we can do it inline.
     
     * Let's define lanes:
     * ymm0 lanes: 0,1,2,3 -> v[0], v[1], v[2], v[3]
     * ymm1 lanes: 0,1,2,3 -> v[4], v[5], v[6], v[7]
     
     * NET list:
     * 0: 0,1 (ymm0, ymm0)
     * 1: 2,3 (ymm0, ymm0)
     * 2: 4,5 (ymm1, ymm1)
     * 3: 6,7 (ymm1, ymm1)
     * 4: 0,2 (ymm0, ymm0)
     * 5: 1,3 (ymm0, ymm0)
     * 6: 4,6 (ymm1, ymm1)
     * 7: 5,7 (ymm1, ymm1)
     * 8: 1,2 (ymm0, ymm0)  -- cross 128
     * 9: 5,6 (ymm1, ymm1)  -- cross 128
     * 10: 0,4 (ymm0, ymm1)
     * 11: 3,7 (ymm0, ymm1)
     * 12: 1,5 (ymm0, ymm1)
     * 13: 2,6 (ymm0, ymm1)
     * 14: 1,4 (ymm0, ymm1)
     * 15: 3,6 (ymm0, ymm1)
     * 16: 2,4 (ymm0, ymm1)
     * 17: 3,5 (ymm0, ymm1)
     * 18: 3,4 (ymm0, ymm1)
     
     * All 19 comparators can use the broadcast+blend method.
     * It handles intra-reg and cross-reg uniformly.
     * It handles cross-128-bit lanes correctly.
     
     * Implementation details for Broadcast Lane X of Reg S to all lanes of Reg D:
     * Input: S (ymm0/ymm1), X (0-3), D (temp ymm2), T (temp ymm3 - can reuse).
     * If X < 2:
     *   vperm2f128 $0x00, S, S, D    # D = [S.lo, S.lo]
     *   vpermq $B, D, D              # B = 0 if X==0 else 0x55 (01010101b)
     * Else:
     *   vperm2f128 $0x31, S, S, D    # D = [S.hi, S.hi]
     *   vpermq $B, D, D              # B = 0 if X==2 else 0x55
     
     * Blend Lane X of Reg D with value from Reg V (broadcasted):
     * vblendpd $MASK, D, V, D
     * MASK has bit X set.
     * Masks: Lane 0: 1, Lane 1: 2, Lane 2: 4, Lane 3: 8.
     
     * Comparator Sequence:
     * For each (regA, laneA, regB, laneB):
     *   BCAST(regA, laneA, %ymm2, %ymm3)  # ymm2 = broadcast(regA[laneA])
     *   BCAST(regB, laneB, %ymm3, %ymm4)  # ymm3 = broadcast(regB[laneB]) (ymm4 scratch for vpermq? vpermq needs dest. Can use ymm3 as dest for 2nd vpermq).
     *   Actually BCAST overwrites the dest reg.
     *   BCAST(regA, laneA, %ymm2, %ymm5) -> ymm2 = bcastA.
     *   BCAST(regB, laneB, %ymm3, %ymm5) -> ymm3 = bcastB.
     *   vminpd %ymm2, %ymm3, %ymm4  # ymm4 = min
     *   vmaxpd %ymm2, %ymm3, %ymm5  # ymm5 = max
     *   vblendpd $MASK_A, regA, %ymm4, regA
     *   vblendpd $MASK_B, regB, %ymm5, regB
     
     * Wait, vminpd %ymm2, %ymm3, %ymm4 -> %ymm4 = min(%ymm2, %ymm3).
     * vmaxpd %ymm2, %ymm3, %ymm5 -> %ymm5 = max(%ymm2, %ymm3).
     * Then blend min into regA, max into regB.
     * Correct.
     
     * Registers used: ymm0, ymm1 (data), ymm2, ymm3, ymm4, ymm5 (temps). Plenty.
     
     * Let's write the code.
