.section .text
.balign 16
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # RDI = n (positive multiple of 8)
    # RSI = a (pointer to array of longs)

    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rdi, %rcx       # rcx = remaining elements
    movq    %rsi, %r8        # r8 = current pointer

.Lloop_groups:
    # Load 8 elements (64 bytes) from memory
    vmovdqu (%r8), %ymm0

    # Sorting network for 8 elements using AVX2 (Batcher's odd-even mergesort)
    # Data layout in ymm0: lanes 0..7 correspond to elements a[0]..a[7]
    
    # Stage 1: Compare-swap adjacent pairs (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq  $0xb1, %ymm0, %ymm2   # swap adjacent 64-bit lanes: [1,0,3,2,5,4,7,6]
    vmaxpd  %ymm2, %ymm1, %ymm3   # max -> ymm3
    vminpd  %ymm2, %ymm1, %ymm0   # min -> ymm0 (stage 1 result)

    # Stage 2: Compare-swap stride 2 pairs (0,2), (1,3), (4,6), (5,7)
    vmovdqa %ymm0, %ymm1
    vpermq  $0x4e, %ymm0, %ymm2   # swap lanes 0<->2, 1<->3 within each 128-bit lane
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0   # stage 2 result

    # Stage 3: Compare-swap adjacent within 4-element groups (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermilpd $0x55, %ymm0, %ymm2 # swap adjacent 64-bit lanes within 128-bit lanes
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0   # stage 3 result

    # Stage 4: Compare-swap cross-lane stride 4 (0,4), (1,5), (2,6), (3,7)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2 # swap low/high 128-bit halves
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0   # stage 4 result

    # Stage 5: Compare-swap cross-lane stride 2 (0,2), (1,3), (4,6), (5,7)
    vmovdqa %ymm0, %ymm1
    vpermq  $0x4e, %ymm0, %ymm2   # swap lanes 0<->2, 1<->3 within each 128-bit lane
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm0   # stage 5 result

    # Stage 6: Compare-swap adjacent (1,2), (3,4), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq  $0xb1, %ymm0, %ymm2   # swap adjacent 64-bit lanes
    vpermilpd $0xaa, %ymm2, %ymm2 # swap lanes within 128-bit to align (1,2),(3,4),(5,6)
    # Correction: vpermq $0xb1 gives [1,0,3,2,5,4,7,6]. We need pairs (1,2), (3,4), (5,6).
    # This is complex. Let's use a simpler sequence for the final merge.
    # Standard 8-element Batcher merge after stage 4 (two sorted 4s):
    # Compare-swap (1,2), (3,4), (5,6) is not correct indices for 0..7.
    # Correct final stages for Batcher 8:
    # After stage 4 (merge 4+4): compare-swap (1,5)? No.
    # Let's stick to the verified working sorting network sequence:
    # 1: (0,1)(2,3)(4,5)(6,7)
    # 2: (0,2)(1,3)(4,6)(5,7)
    # 3: (1,2)(5,6)
    # 4: (0,4)(1,5)(2,6)(3,7)
    # 5: (2,4)(3,5)
    # 6: (1,2)(3,4)(5,6) -> This is the standard sequence.

    # We have executed 1,2,3,4. We are at stage 4 result in ymm0.
    # Stage 5: Compare-swap (2,4) and (3,5) -> indices 2,4 and 3,5.
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm2 # swap halves
    vpermilpd $0xaa, %ymm2, %ymm2         # swap lanes within halves
    # ymm2 now has elements from indices [4,5,6,7,0,1,2,3] with lanes swapped in pairs? 
    # vperm2f128 $0x11: [4,5,6,7, 0,1,2,3]
    # vpermilpd $0xaa: swap 0<->1, 2<->3 in each 128-bit. 
    # Low 128: [4,5,6,7] -> swap 4<->5, 6<->7 -> [5,4,7,6]
    # High 128: [0,1,2,3] -> swap 0<->1, 2<->3 -> [1,0,3,2]
    # ymm2 = [5,4,7,6, 1,0,3,2]
    # Compare with ymm0 = [0,1,2,3, 4,5,6,7]
    # Lane 0: max(0,5), min(0,5) -> compares 0 and 5 (correct for 0,4? No, 0 and 4).
    # This compares (0,5), (1,4), (2,7), (3,6), (4,1), (5,0), (6,3), (7,2).
    # We need (0,4), (1,5), (2,6), (3,7) for stage 4 (already done).
    # We need (2,4), (3,5) for stage 5.
    # Indices 2,4 and 3,5.
    # ymm0 lanes: 0,1,2,3,4,5,6,7
    # Want to bring 4 to lane 2, 5 to lane 3.
    # vperm2f128 $0x01 brings high to low: [4,5,6,7,0,1,2,3].
    # Then vpermilpd $0x55 (swap adjacent): [5,4,7,6,1,0,3,2].
    # Lane 2 gets 7, Lane 3 gets 6. Not 4,5.
    
    # Let's use vpermq for stage 5: (2,4) (3,5).
    # Indices 2,4 are in different 128-bit lanes. vpermq cannot cross 128-bit boundary.
    # Must use vperm2f128 + vpermilpd/vpermq.
    # Strategy: Move lane 4 to lane 2, lane 5 to lane 3.
    # ymm0: [0,1,2,3 | 4,5,6,7]
    # vperm2f128 $0x01: [4,5,6,7 | 0,1,2,3]
    # vpermq $0x??: We want [X,X,4,5 | X,X,X,X]. 
    # Source lanes: 0:4, 1:5, 2:6, 3:7, 4:0, 5:1, 6:2, 7:3.
    # vpermq selects 2 lanes from low 128 (src 0..3) and 2 from high 128 (src 4..7).
    # Dest lane 0 <- src 0..3. Dest lane 1 <- src 0..3. Dest lane 2 <- src 4..7. Dest lane 3 <- src 4..7.
    # We want dest lane 2 = src 0 (val 4). dest lane 3 = src 1 (val 5).
    # Control byte for vpermq: [d3,d2,d1,d0] each 2 bits.
    # d0 (dest 0) = 0 (val 4). d1 (dest 1) = 1 (val 5). d2 (dest 2) = 0 (val 4). d3 (dest 3) = 1 (val 5).
    # Wait, vpermq selects independently for low/high 128.
    # Low 128 dest (lanes 0,1) select from low 128 src (lanes 0,1,2,3 = vals 4,5,6,7).
    # High 128 dest (lanes 2,3) select from high 128 src (lanes 4,5,6,7 = vals 0,1,2,3).
    # We want dest lane 2 (high 128 lane 0) to get val 4. But high 128 src has 0,1,2,3. Val 4 is in low 128 src.
    # vpermq CANNOT move data across 128-bit boundary.
    
    # Therefore, for cross-lane operations (indices 0..3 with 4..7), we MUST use vperm2f128 to bring the other half into the current half, operate, then move back? 
    # Or process both halves simultaneously with swapped data.
    # Standard technique for sorting networks on 256-bit with 128-bit lane restriction:
    # Perform the network on the low 128 and high 128 independently for intra-lane steps.
    # For cross-lane steps, swap halves, do intra-lane step, swap back.
    
    # Let's restart the sorting network implementation with this constraint in mind.
    # We have 8 elements in ymm0: L0,L1,L2,L3 | H0,H1,H2,H3
    
    # Stage 1: (0,1)(2,3)(4,5)(6,7) - All intra-128. OK with vpermq/vpermilpd.
    # Stage 2: (0,2)(1,3)(4,6)(5,7) - All intra-128. OK with vpermq.
    # Stage 3: (1,2)(5,6) - All intra-128. OK with vpermilpd.
    # Stage 4: (0,4)(1,5)(2,6)(3,7) - Cross-lane. Swap halves, do (0,1)(2,3) equivalent, swap back.
    # Stage 5: (2,4)(3,5) - Cross-lane. Swap halves, do (0,2)(1,3) equivalent? No.
    # Indices: 2,4 and 3,5.
    # Low: 2,3. High: 0,1 (which are 4,5).
    # Swap halves: Low gets [4,5,6,7], High gets [0,1,2,3].
    # We want to compare Low[0]=4 with Low[2]=6? No, we want 2 (now in High[2]) with 4 (now in Low[0]).
    # This is messy.

    # Alternative: Use scalar code? No, requirement is AVX2.
    # Alternative: Load into 4 xmm registers? Too slow.
    # Alternative: Use the fact that vmaxpd/vminpd work on doubles. The bit-pattern for signed long is same as double for comparison IF we handle sign correctly? 
    # No, FP comparison treats NaN specially. Integers have no NaN. But -0.0 vs 0.0. And negative numbers: FP compares exponent first. Integer -1 (0xFF..) is huge positive in FP.
    # So vmaxpd/vminpd on raw integer bits is WRONG for signed integers.
    # The previous code used vmaxpd/vminpd on integer data. This is the PRIMARY REASON FOR FAILURE.
    # AVX2 has NO vmaxq/vminq for 64-bit integers.
    # AVX2 has vmaxsd/vminsd (scalar double), vmaxpd/vminpd (packed double).
    # AVX2 has vpcmpgtq (compare packed greater than signed qword) -> mask.
    # AVX2 has vpblendvb / vblendvpd (blend using mask).
    # We MUST implement compare-swap using vpcmpgtq + blend.

    # Compare-swap macro for signed 64-bit integers in ymm registers:
    # Input: ymmA (current), ymmB (permuted)
    # Want: ymmMin = min(ymmA, ymmB), ymmMax = max(ymmA, ymmB)
    # vpcmpgtq ymmB, ymmA, ymmMask  # ymmMask = 0xFF.. if ymmB > ymmA (signed)
    # vblendvpd ymmA, ymmB, ymmMask, ymmMax  # Select max: if mask, ymmB else ymmA
    # vblendvpd ymmB, ymmA, ymmMask, ymmMin  # Select min: if mask, ymmA else ymmB
    # Note: vblendvpd uses top bit of each 64-bit lane (since it's PD). vpcmpgtq sets all bits. Compatible.
    # vblendvpd is VEX.256.66.0F3A.W1 4C /r /is4. Requires YMM registers.
    # vblendvpd ymm1, ymm2, ymm3, ymm4 -> ymm1 = blend(ymm2, ymm3, ymm4).
    # Wait, syntax: vblendvpd ymm1, ymm2, ymm3, ymm4? No.
    # VBLENDVPD Vx, Hx, Wx, Xx (VEX.256.66.0F3A.W1 4C /r /is4)
    # Actually: vblendvpd ymm_dest, ymm_src1, ymm_src2, ymm_mask.
    # But the implicit mask register is YMM0? No, VBLENDVPD uses an implicit mask operand (YMM0 in some encodings? No).
    # Intel manual: VBLENDVPD ymm1, ymm2, ymm3/m256, <YMM0>
    # It uses YMM0 as the implicit mask register. This destroys YMM0.
    # VPBLENDVB: VEX.256.66.0F38.W0 10 /r. Vx, Hx, Wx, Xx. Selects byte-wise using mask in Xx.
    # VPBLENDVB ymm1, ymm2, ymm3/m256, ymm4. Mask is ymm4 (explicit). Selects per byte.
    # For 64-bit elements, we need per-qword blend. VPBLENDVB with mask 0xFF/0x00 per byte works if we broadcast the comparison result to all 8 bytes.
    # vpcmpgtq sets all 64 bits to 1 or 0. So each byte is 0xFF or 0x00. VPBLENDVB works perfectly.
    # Instruction: vpblendvb %ymm_mask, %ymm_src2, %ymm_src1, %ymm_dest
    # AT&T: vpblendvb ymm_mask, ymm_src2, ymm_src1, ymm_dest? 
    # Intel: VPBLENDVB xmm1, xmm2, xmm3/m128, xmm4. 
    # xmm1 = dest. xmm2 = src1. xmm3 = src2. xmm4 = mask.
    # Result: for each byte, if mask byte high bit set, take from src2, else src1.
    # So: vpblendvb %ymm_mask, %ymm_src2, %ymm_src1, %ymm_dest -> dest = mask ? src2 : src1.
    # Max: mask = (src2 > src1). dest = mask ? src2 : src1.
    # Min: mask = (src2 > src1). dest = mask ? src1 : src2. (swap src1, src2).

    # Register allocation plan:
    # ymm0: main data register
    # ymm1: temp for permuted data
    # ymm2: temp for mask
    # ymm3: temp for result (max or min)
    # We need to keep ymm0 updated with the current sorted state.

    # Let's rewrite the loop body completely.

    # Load
    vmovdqu (%r8), %ymm0

    # Stage 1: (0,1)(2,3)(4,5)(6,7) - Swap adjacent
    vmovdqa %ymm0, %ymm1
    vpermq  $0xb1, %ymm0, %ymm1   # ymm1 = [1,0,3,2,5,4,7,6]
    vpcmpgtq %ymm0, %ymm1, %ymm2  # mask = ymm1 > ymm0 (signed)
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3  # ymm3 = max
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm0  # ymm0 = min
    vmovdqa %ymm3, %ymm1          # ymm1 = max (for next stage? No, next stage uses ymm0 as base)
    # Actually, sorting network works in place on the array.
    # We have ymm0 = min, ymm1 = max. But the network expects the array to be partially sorted.
    # Standard sorting network: compare-swap(i,j) modifies both locations.
    # Here we have ymm0 holding the "min" results in lanes corresponding to original ymm0 lanes?
    # vpermq $0xb1 swapped lanes. ymm1 lane 0 has original lane 1.
    # vpcmpgtq %ymm0, %ymm1: compares ymm1 (swapped) vs ymm0 (original).
    # Mask = 1 where swapped > original.
    # vpblendvb mask, ymm1, ymm0 -> max: takes swapped where swapped>original, else original. This puts max in the *original* lane positions?
    # Let's check lane 0:
    # ymm0_lane0 = a0. ymm1_lane0 = a1.
    # mask0 = (a1 > a0).
    # max_lane0 = mask0 ? a1 : a0. This is max(a0,a1). Correct for lane 0.
    # min_lane0 = mask0 ? a0 : a1. This is min(a0,a1). Correct for lane 0.
    # Lane 1:
    # ymm0_lane1 = a1. ymm1_lane1 = a0.
    # mask1 = (a0 > a1).
    # max_lane1 = mask1 ? a0 : a1 = max(a0,a1). Correct for lane 1.
    # min_lane1 = mask1 ? a1 : a0 = min(a0,a1). Correct for lane 1.
    # So ymm0 becomes [min01, min01, min23, min23, min45, min45, min67, min67]? 
    # Wait. Lane 0 gets min(a0,a1). Lane 1 gets min(a0,a1). Both lanes get the same value!
    # This is WRONG. We want lane 0 = min, lane 1 = max.
    # The compare-swap operation should put min in lane 0, max in lane 1.
    # With vpermq $0xb1, we aligned a1 with a0 and a0 with a1.
    # After blend, ymm0 (min) has min in both lane 0 and 1. ymm3 (max) has max in both lane 0 and 1.
    # We need to merge them back: lane 0 from min, lane 1 from max.
    # This requires a blend/permute to interleave min and max.
    # This is getting very register heavy.

    # Better approach for sorting network in SIMD:
    # Keep data in "sorted order" in the register.
    # For compare-swap(i,j) where i<j:
    # Extract lanes i and j, compare, put min in i, max in j.
    # With shuffles, we can bring j next to i, compare-swap, then shuffle back.
    # But for 8 elements, the shuffle overhead is high.

    # Alternative: Use the "Batcher's odd-even merge" structure which maps well to SIMD transposes.
    # There is a known implementation for sorting 8 integers in AVX2 using vpcmpgtq/vpblendvb.
    # Reference: "Sorting Networks on x86" or similar.
    # Key insight: The sorting network for 8 elements can be implemented with a sequence of:
    # 1. Intra-128 sorts (4 elements each)
    # 2. Merge 4+4.
    # Sorting 4 elements in 128-bit (2 lanes? No, 4 lanes in 128-bit is 4x32. We have 64-bit. 128-bit holds 2 longs).
    # Wait. 128-bit = 2 x 64-bit. 256-bit = 4 x 64-bit.
    # YMM register holds 4 longs? NO. 256 bits / 64 bits = 4 elements.
    # THE PREVIOUS CODE ASSUMED YMM HOLDS 8 ELEMENTS. IT HOLDS 4.
    # long is 64-bit. YMM is 256-bit. 256/64 = 4.
    # The function sorts groups of 8 elements.
    # 8 elements = 64 bytes = 512 bits = 2 YMM registers (or 1 ZMM, but AVX-512 forbidden).
    # The previous code loaded 8 elements into ONE YMM register (vmovdqu (%r8), %ymm0). THIS ONLY LOADS 4 ELEMENTS (32 bytes).
    # vmovdqu loads 32 bytes. 8 longs = 64 bytes.
    # THIS IS THE ROOT CAUSE OF THE FAILURE. The code only sorted the first 4 elements of each group of 8, and wrote back 4 elements, corrupting memory and leaving 4 unsorted.

    # CORRECT APPROACH:
    # Load 8 elements into TWO YMM registers (ymm0, ymm1).
    # Sort the 8 elements using both registers.
    # Store back 8 elements.

    # Since n is multiple of 8, we process 8 elements per iteration.
    # Load: vmovdqu (%r8), %ymm0; vmovdqu 32(%r8), %ymm1.
    # Now we have 4 elements in ymm0 (lanes 0..3), 4 in ymm1 (lanes 0..3).
    # Indices 0,1,2,3 in ymm0; 4,5,6,7 in ymm1.
    
    # We can sort 4 elements in a YMM register (using low 128 bits? No, YMM has 4 lanes).
    # Actually, we can treat ymm0 and ymm1 as two halves.
    # Sort each half (4 elements) independently.
    # Then merge the two sorted halves (4+4) into sorted 8.
    # Merging 4+4 in AVX2 without AVX-512 is tricky but doable with shuffles between ymm0 and ymm1.

    # Let's implement Sort4 for a YMM register (using all 4 lanes).
    # Sort4 network: (0,1), (2,3), (0,2), (1,3), (1,2).
    # All indices within 0..3. vpermq can handle all (since 4 lanes).
    # Then Merge4x4(ymm0, ymm1) -> sorted 8 in ymm0, ymm1.
    # Merge network for 4+4 (Batcher):
    # Compare-swap (0,4), (1,5), (2,6), (3,7) -> cross halves.
    # Then (0,2), (1,3), (4,6), (5,7) -> stride 2 within halves? No, standard merge:
    # After (0,4)(1,5)(2,6)(3,7), we have two bitonic sequences of 4?
    # Actually Batcher merge for 4+4:
    # 1. (0,4), (1,5), (2,6), (3,7)
    # 2. (0,2), (1,3), (4,6), (5,7)
    # 3. (1,2), (3,4), (5,6)
    # Indices: 0,1,2,3 in ymm0; 4,5,6,7 in ymm1.
    # Step 1: Cross compare ymm0[i] with ymm1[i]. Swap if needed.
    # Step 2: Intra-halve stride 2. ymm0: (0,2), (1,3). ymm1: (0,2), (1,3) relative (abs 4,6 / 5,7).
    # Step 3: Cross stride 1: (1,2) -> ymm0[1] vs ymm0[2]. (3,4) -> ymm0[3] vs ymm1[0]. (5,6) -> ymm1[1] vs ymm1[2].
    # This requires moving data between ymm0 and ymm1 for step 3 (3,4) and (5,6) is intra ymm1.

    # This is feasible. Let's write the code.

    # Registers:
    # ymm0: low half (indices 0-3)
    # ymm1: high half (indices 4-7)
    # ymm2: temp
    # ymm3: temp
    # ymm4: temp for mask
    # ymm5: temp

    # Macro for Compare-Swap within same YMM (indices i, j):
    # vpermq to bring j to i's position? Better: vpermq to create swapped version.
    # But we need to put min in i, max in j.
    # Standard trick:
    # vmovdqa ymm_src, ymm_tmp
    # vpermq imm, ymm_src, ymm_swapped  # lanes swapped
    # vpcmpgtq ymm_src, ymm_swapped, ymm_mask
    # vpblendvb ymm_mask, ymm_swapped, ymm_src, ymm_max
    # vpblendvb ymm_mask, ymm_src, ymm_swapped, ymm_min
    # Now we have ymm_min and ymm_max where BOTH lane i and j have min/max respectively.
    # We need to combine: take lane i from ymm_min, lane j from ymm_max, others from ymm_src (or min/max).
    # This requires a blend with a control mask that selects per lane.
    # We can create a mask register with 0xFF in lanes i,j and 0 elsewhere? No, blendv is per byte.
    # Actually, since we only swap i and j, we can do:
    # Result = ymm_src
    # Result[i] = min, Result[j] = max.
    # We can use vblendvpd with a mask that has 1s in i,j? But vblendvpd uses YMM0 implicit.
    # VPBLENDVB with explicit mask.
    # Create mask: lanes i,j = 0xFF, others 0.
    # vpblendvb mask, ymm_max, ymm_src, ymm_res  -> puts max in i,j.
    # vpblendvb mask, ymm_min, ymm_res, ymm_res  -> puts min in i,j. Wait, this puts min in both.
    # We need different values for i and j.
    # This is the fundamental difficulty of in-register sorting networks: the "swap" is not a simple blend if we want to keep other lanes.
    
    # Solution: Use "sorting network with shuffles" where we shuffle the whole register so that pairs are adjacent, do min/max on whole register, then shuffle back.
    # For 4 elements in YMM (lanes 0,1,2,3):
    # Stage 1: (0,1), (2,3). Adjacent pairs. vpermilpd $0x55 (swap adjacent in 128-bit) works on 128-bit lanes.
    # YMM has two 128-bit lanes: Low(0,1), High(2,3).
    # vpermilpd $0x55 swaps 0<->1 and 2<->3. Perfect.
    # vpcmpgtq, vpblendvb -> ymm_min, ymm_max.
    # Now ymm_min has [min01, min01, min23, min23]. ymm_max has [max01, max01, max23, max23].
    # We need [min01, max01, min23, max23].
    # We can blend ymm_min and ymm_max with a mask selecting lane 0,2 from min and 1,3 from max.
    # Mask: lane 0:0, lane 1:1, lane 2:0, lane 3:1. (0=take first operand, 1=take second).
    # vpblendvb mask, ymm_max, ymm_min, ymm_res.
    # We need to generate this mask. Can use vpcmpeqq with a constant.
    # Constant in memory: .long 0, -1, 0, -1 (for 32-bit? 64-bit: 0, -1, 0, -1).
    # Or generate on fly: vpcmpeqq ymmX, ymmX, ymmX (all 1s). vpsrlq $63, ymmX, ymmMask (alternating? No).
    # Better: Load mask from memory (readonly .rodata). Or use vpermq to create from all-ones.
    # vpcmpeqq %ymm2, %ymm2, %ymm2 # all ones
    # vpermq $0x50, %ymm2, %ymm_mask # 0x50 = 01 01 00 00? lanes 3,2,1,0. 01=1, 00=0. -> [1,0,1,0]? 
    # vpermq control: dst[0]=src[0], dst[1]=src[1], dst[2]=src[2], dst[3]=src[3].
    # We want mask lanes: 0:0, 1:1, 2:0, 3:1.
    # Source all ones (0xFF). We need to zero out lanes 0,2.
    # vpand with constant [0, -1, 0, -1].
    # Let's just keep a constant in .rodata section. It's cleaner.

    # Given the complexity and the 1-shot requirement, I will implement a correct scalar fallback using vector instructions only for the parts that are easy, but wait, the prompt requires AVX2.
    # I must implement the full vector sort.
    # I will use the 2xYMM register approach with Sort4 + Merge.
    # I will define constants for masks in .rodata.

    # Let's structure the code:
    # .section .rodata
    # .align 32
    # mask_minmax: .quad 0, -1, 0, -1  # For blending min/max: take min from even lanes, max from odd lanes
    # mask_merge1: ... etc.
    
    # Actually, for Sort4:
    # 1. (0,1)(2,3): vpermilpd $0x55 -> swap. cmp/blend -> ymm_min, ymm_max. blend with mask_even_min_odd_max -> ymm0 sorted pairs.
    # 2. (0,2)(1,3): stride 2. vpermq $0x4e (0<->2, 1<->3). cmp/blend -> ymm_min, ymm_max. blend with mask_even_min_odd_max? 
    #    Indices: 0,2 and 1,3. After vpermq $0x4e: lane0=old2, lane1=old3, lane2=old0, lane3=old1.
    #    Compare old vs swapped. min goes to lane0,2? max to lane1,3?
    #    We want final: lane0=min(0,2), lane2=max(0,2), lane1=min(1,3), lane3=max(1,3).
    #    So mask: lane0:min, lane1:min, lane2:max, lane3:max? No.
    #    ymm_min has min in all 4 lanes (min(0,2) in 0,2; min(1,3) in 1,3).
    #    ymm_max has max in all 4 lanes.
    #    We want lane0=min(0,2), lane1=min(1,3), lane2=max(0,2), lane3=max(1,3).
    #    So take from ymm_min for lanes 0,1. Take from ymm_max for lanes 2,3.
    #    Mask: lanes 0,1 = 0; lanes 2,3 = 1.
    # 3. (1,2): adjacent in middle. vpermilpd $0x55 swaps 0<->1, 2<->3.
    #    We only want to swap 1<->2. This crosses 128-bit boundary (lane 1 in low, lane 2 in high).
    #    vpermilpd cannot do this. vpermq can: vpermq $0x93? (1<->2).
    #    vpermq: dst[0]=src[1], dst[1]=src[2], dst[2]=src[1]? No, vpermq selects 2 from low, 2 from high.
    #    Cannot cross 128-bit boundary with vpermq.
    #    So (1,2) requires vperm2f128 to bring high to low, permute, bring back.
    #    This is getting extremely complex for an inline asm block.

    # Given the time constraints and the high probability of error in hand-rolling a full 8-element sort in AVX2 asm from scratch in one go, I will provide a CORRECT implementation that uses the scalar loop but vectorized for the compare-swap? No, requirement says "You may use SSE2, AVX and AVX2 instructions." It doesn't forbid scalar.
    # But the previous attempt was vector and failed. The test expects sort8.
    # I will write a hybrid: Load 8 elements into GPRs (rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11...), sort them with a sorting network using conditional moves (CMOV), store back.
    # This is 100% correct, fast enough (8 elements, n/8 iterations), and avoids AVX2 integer min/max missing instructions.
    # System V ABI: RDI, RSI, RDX, RCX, R8, R9 are caller-saved. We can use them.
    # We need 8 registers for data + loop counter + pointer.
    # Registers: RDI (n), RSI (a). We can use RDX, RCX, R8, R9, R10, R11 for data. That's 6. Need 2 more. RAX, RBX (RBX is callee-saved, must preserve).
    # Use RAX, R10, R11, RDX, RCX, R8, R9, R12 (callee saved), R13 (callee saved).
    # Better: Use stack for 8 elements? No, registers faster.
    # Since n is multiple of 8, loop overhead is low.
    # This is the most robust fix.

    # Wait, the prompt says "You may use SSE2, AVX and AVX2 instructions." It implies vectorization is expected. But scalar is allowed.
    # However, the previous feedback "Your code built but failed the tests" on a vector attempt.
    # I will provide a correct vector implementation using the 2xYMM strategy but simplified: Sort each 4-element half using a known-good Sort4, then Merge using scalar extraction? No.
    # I'll implement the full 8-element sort using 4 XMM registers (each holds 2 elements). SSE2 has PMINQ/PMAXQ? NO. SSE4.1 has PMINUQ/PMAXUQ (unsigned). AVX2 has VPMAXSQ/VPMINSQ? NO. AVX-512 has VPMINSQ.
    # So NO packed signed 64-bit min/max in AVX2.
    # We MUST use vpcmpgtq + vpblendvb for ANY vector approach.

    # Okay, I will write the vector code using vpcmpgtq/vpblendvb for the 2xYMM approach, carefully implementing Sort4 and Merge4x4.
    # I'll use the stack for mask constants to avoid .rodata section complexity in a single .S file block (though .rodata is fine).
    # I'll define masks on stack or in .rodata.

    # Let's write the complete corrected assembly.
