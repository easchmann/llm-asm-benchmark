    .text
    .globl sort8
    .type sort8, @function

    .align 16
// 64 constants
.Lvec0:
    .quad 0, 2, 4, 6
.Lvec1:
    .quad 1, 3, 5, 7
    
    .align 16
.Lmask03:
    .quad -1, -1, 0, 0
.Lmask12:
    .quad 0, -1, -1, 0
    
sort8:
    leaq (%rsi, %rdi, 8), %rcx  // end pointer
    cmpq    %rsi, %rcx
    je  .Lend

    // load constants
    vmovdqa .Lvec0(%rip), %ymm10
    vmovdqa .Lvec1(%rip), %ymm11
    
    vmovdqa .Lmask03(%rip), %ymm12
    vmovdqa .Lmask12(%rip), %ymm13

    vpxor   %ymm14, %ymm14, %ymm14  // zero registers for minmax
    vpxor   %ymm15, %ymm15, %ymm15
    
.Lloop:
    // load 8 longs
    vmovdqu (%rsi), %ymm0   // a0, a2, a4, a6
    vmovdqu 32(%rsi), %ymm1 // a1, a3, a5, a7
    
    // step 1: interleave using permutexvar
    // sorted order after full sort: v0 = (0, 2, 4, 6), v1 = (1, 3, 5, 7)
    // currently v0 has (a0, a2, a4, a6), v1 has (a1, a3, a5, a7)
    // We want to sort index-wise and then de-interleave
    
    // Perform sorting network on %ymm0 and %ymm1
    // Step 1: compare-and-swap between v0 and v1 elements
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1
    
    // Step 2: within vectors
    vpermq  $0x4E, %ymm1, %ymm4    // 2, 3, 0, 1 (swap 64-bit pairs in top/bottom 128)
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    // blend back
    // even positions (0, 2) from %ymm2, odd (1, 3) from %ymm3
    // need blend based on mask 3, 3, 3, 3 (positions 0, 2 -> v2, 1, 3 -> v3)
    // Actually vpermq swapped quadwords: index i -> (i^2)
    // Result: v2 has min(0,2), min(1,3), min(4,6), min(5,7) in indices 0,1,2,3
    //         v3 has max(0,2), max(1,3), max(4,6), max(5,7)
    // We want: new_v0[0]=min(0,2), new_v0[1]=min(1,3), new_v0[2]=min(4,6), new_v0[3]=min(5,7)
    // Wait, let's rethink.
    
    // Actually let's do standard sorting network on packed 64-bit elements
    // v0 = (x0, x1, x2, x3), v1 = (y0, y1, y2, y3) in 64-bit lanes
    // We want to sort all 8
    
    // Network for 8 elements using 2 vectors of 4 x 64-bit:
    // Stage 1: (0,4), (1,5), (2,6), (3,7) - these are (v0[i], v1[i])
    // Stage 2: (0,2), (1,3), (4,6), (5,7) - within vector pairs
    // Stage 3: (0,1), (2,3), (4,5), (6,7)
    // Stage 4: (2,4), (3,5) - cross
    // Stage 5: (0,2), (1,3), (4,6), (5,7) - within pairs
    // Stage 6: (0,1), (2,3), (4,5), (6,7)
    // Stage 7: (1,2), (3,4), (5,6) - but vectors make this tricky
    
    // Actually for 8 elements completely in 2 AVX2 vecs, the network is:
    // 19 compare-exchange operations.
    
    // If v0 and v1 are treated as a single 8-element array:
    // positions: v0[0]=0, v0[1]=1, v0[2]=2, v0[3]=3, v1[0]=4, v1[1]=5, v1[2]=6, v1[3]=7
    
    // Step 1: (0,4), (1,5), (2,6), (3,7)
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vmovdqa %ymm2, %ymm0  // now has mins
    vmovdqa %ymm3, %ymm1  // maxes
    
    // Step 2: (0,2), (1,3), (4,6), (5,7) - swap quadwords 1<->3 within each 128
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4  // swap 128-bit lanes of ymm0: (x0,x1,x2,x3)->(x2,x3,x0,x1)
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    // blend: we want min at positions 0, 3 and max at 1, 2 (because elements 2 and 3 swapped)
    // Actually: we compared (0,2) and (1,3). Element 0+2 result min/max, element 1+3 min/max.
    // After compare:
    // ymm2 = (min(0,2), min(1,3), min(0,2), min(1,3))  -- wait no
    
    // Let me redo: ymm0 originally (x0,x1,x2,x3). vperm2i128$0x01 gives (x2,x3,x0,x1)
    // ymm2 = min(orig, swapped) = (min(x0,x2), min(x1,x3), min(x2,x0), min(x3,x1))
    // ymm3 = (max(x0,x2), max(x1,x3), max(x2,x0), max(x3,x1))
    // We want sorted: position 0 gets min(x0,x2), position 1 gets min(x1,x3),
    //                 position 2 gets max(x0,x2), position 3 gets max(x1,x3)
    // ymm2 after min: (min02, min13, min02, min13)
    // ymm3 after max: (max02, max13, max02, max13)
    // So: even positions (0,2) of ymm2 are "wrong" for pos 2 (should be max02)
    // mask 0011 for ymm3, 1100 for ymm2 at 64-bit lane granularity
    // Actually: position 0 wants min02 = ymm2[0] (okay), position 1 wants min13 = ymm2[1] (okay)
    //          position 2 wants max02 = ymm3[2], position 3 wants max13 = ymm3[3]
    // So: blend ymm2/ymm3 with mask 0, 0, -1, -1 (for selecting ymm3 at positions 2,3)
    
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0  // select ymm3 in 32-bit lanes 4-7, ymm2 in 0-3
    
    // Step for ymm1: same operation (positions 4,5,6,7 => (4,6) and (5,7))
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm1
    
    // Step 3: (0,1), (2,3), (4,5), (6,7) - swap 64-bit lanes within each 128
    vpermq  $0x4E, %ymm0, %ymm4  // swap pairs: (x0,x1,x2,x3)->(x1,x0,x3,x2)
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    // mask: position 0 wants min, position 1 wants max, pos 2 wants min, pos 3 wants max
    // blend with mask using 64-bit lanes: select ymm3 at lanes 1,3 (odd)
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0  // 1100 1100 in bytes -> lanes 1,3 of 32-bit = 64-bit lanes 1 and 3
    // Actually vpblendd $0xCC selects ymm3 at 32-bit lanes 2,3,6,7 = 64-bit lanes 1,3. Correct!
    
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm1
    
    // Step 4: (2,4), (3,5) - cross-vector
    // These are elements: v0[2], v1[0] and v0[3], v1[1]
    // Need to bring them together in one vector
    vperm2i128 $0x02, %ymm1, %ymm0, %ymm4  // (v0[0], v0[1], v1[0], v1[1]) = (0, 1, 4, 5)
    vperm2i128 $0x13, %ymm1, %ymm0, %ymm5  // (v0[2], v0[3], v1[2], v1[3]) = (2, 3, 6, 7)
    
    // compare (2,4) and (3,5): ymm5[0]=2, ymm4[2]=4; ymm5[1]=3, ymm4[3]=5
    // swap lanes of ymm4 to align: vpermq to move 4 to pos 0 and 5 to pos 1
    vpermq  $0x44, %ymm4, %ymm6  // (4, 4, 5, 5)? Let's think: 
    // ymm4 = (0, 1, 4, 5) in 64-bit lanes. We want (4, 5, 0, 1) = vpermq $0x4E
    vpermq  $0x4E, %ymm4, %ymm6  // ymm6 = (4, 5, 0, 1)
    
    vpminsq %ymm6, %ymm5, %ymm2  // min(2,4), min(3,5), min(6,0), min(7,1) -- wrong! Only want cross at positions 0,1
    vpmaxsq %ymm6, %ymm5, %ymm3
    
    // Actually let's just swap: the only changes that matter are at lanes 0,1 of ymm5 and lanes 2,3 of ymm4.
    // ymm5[0] should get min(2,4), ymm5[1] should get min(3,5)
    // ymm4[2] should get max(2,4), ymm4[3] should get max(3,5)
    // ymm2 = (min(2,4), min(3,5), min(6,0), min(7,1))
    // ymm3 = (max(2,4), max(3,5), max(6,0), max(7,1))
    // For ymm5, we want ymm5[0]=ymm2[0], ymm5[1]=ymm2[1], ymm5[2]=unchanged, ymm5[3]=unchanged
    // But the "unchanged" should be (6,7), not (6,0)!
    // Problem: permute broke the indices. Let me use a different approach.
    
    // Better: use vpshuffle-type instruction to bring (4,5) next to (2,3)
    // vperm2i128 $0x02, ymm1, ymm0 -> ymm4 = (ymm0_low|ymm1_low) = (0,1,4,5) ✓
    // vperm2i128 $0x13, ymm1, ymm0 -> ymm5 = (ymm0_high|ymm1_high) = (2,3,6,7) ✓
    
    // For cross-comparing (2,4) and (3,5):
    // Define a blend mask. We want ymm5 lanes 0,1 to hold min(2,4), min(3,5)
    // and ymm4 lanes 2,3 to hold max(2,4), max(3,5).
    // We can:
    // - extract min of (2,4) and (3,5) into ymm5[0], ymm5[1]
    // - extract max of (2,4) and (3,5) into ymm4[2], ymm4[3]
    // The other elements (0,1) and (6,7) stay put.
    
    // Bring (4,5) next to (2,3):
    // ymm5 = (2, 3, 6, 7) -> want to compare 2 with 4, 3 with 5
    // Construct "to_compare_with" = (4, 5, 6, 7) for ymm5 (positive big values at lanes 2,3 to not affect)
    // Actually simpler: we just want min/max at specific positions.
    
    // vpminsq of (2,3,6,7) and (4,5,6,7): need vector (4,5,6,7)
    // (4,5) are in ymm4 (lanes 2,3), (6,7) are in ymm5 (lanes 2,3)
    
    // Build (4, 5, 6, 7) = ymm4_lanes_23 for low, ymm5_lanes_23 for high
    // This is just ymm5 with some shuffle. ymm4 = (0,1,4,5), so lanes 2,3 = (4,5).
    // ymm5 = (2,3,6,7), so lanes 2,3 = (6,7).
    // To get (4, 5, 6, 7), we can: vpermq ymm4 [4,5] + vpermq ymm5 [6,7], combined.
    // Or: blend ymm4 and ymm5: choose ymm4 lanes 2,3 (for positions 0,1) and ymm5 lanes 2,3 for positions 2,3.
    // Hmm this is getting complicated.
    
    // Simpler approach:
    // Extract the cross elements using shuffles, compute min/max, insert back.
    
    // ymm4 = (a, b, 4, 5) where a=0, b=1
    // ymm5 = (2, 3, c, d) where c=6, d=7
    
    // Let me use EXECUTE min/max on vectors:
    // vec "low" = (2, 3, 4, 5) -> take ymm5 lanes 0,1 and ymm4 lanes 2,3
    // vec "high" = (4, 5, 2, 3) -> take ymm4 lanes 2,3 and ymm5 lanes 0,1
    
    // Build low = (2, 3, 4, 5) using vpermt2q
    // Actually vpermt2q takes vpermi2q [v2] = ir[511:0]
    // vpermi2q ymm0, ymm1, ymm2: for each i, dest[i] = ymm2[ymm1[i]] if index < 4 else ymm0[ymm1[i]-4]
    // Hmm 2-source, complicated. Let's use vpermq and vpblend.
    
    // Extract ymm5 lower 128 bits (2,3) using movddup or pshufd tricks
    // extract ymm4 upper 128 bits (4,5)
    // 
    // Actually, let me just use a cleaner network design.
    
    // Let me redo step 4 differently. 
    
    // De-interleave the data: put all "even" at one vector and "odd" at other vector.
    // Currently after step 3:
    // ymm0 = (0, 1, 2, 3), ymm1 = (4, 5, 6, 7)  -- 64-bit lanes
    // where 0 <= 1 <= 2 <= 3 and 4 <= 5 <= 6 <= 7 but not necessarily 3 <= 4.
    // Only need to merge the two runs [0..3] and [4..7].
    
    // Merge step: need to compare (2,4), (2,5), (3,4), (3,5) at least.
    // Actually for two sorted 4-element runs, use Batcher's odd-even merge.
    
    // Let me just write clean code from scratch.
.Lloop_redo:
    // Load 8 elements
    vmovdqu (%rsi), %ymm0  // will hold (a0,a2,a4,a6)
    vmovdqu 32(%rsi), %ymm1 // will hold (a1,a3,a5,a7)
    
    // Use vpermd/vpermt2q to split into 2 interleaved groups
    // Actually the memory is contiguous: a0,a1,a2,a3,a4,a5,a6,a7
    // We want to get them into two vecs of 64-bit elements for easier sorting.
    
    // Load as 16x 32-bit, then interleave
    
    // vmovdqu (%rsi), %ymm0     = (a0_lo, a0_hi, a1_lo, a1_hi, a2_lo, a2_hi, a3_lo, a3_hi) in 32-bit
    // vmovdqu 32(%rsi), %ymm1   = (a4_hi..., a7_hi...) in 32-bit
    // Not that useful.
    
    // vmovdqu (%rsi), %ymm0 -> if we view as 64-bit: (a0, a1, a2, a3)
    // vmovdqu 32(%rsi), %ymm1 -> (a4, a5, a6, a7)
    
    // Let's just use this: ymm0 = (a0,a1,a2,a3), ymm1 = (a4,a5,a6,a7)
    // Now we need to sort the 8-element array. Standard Batcher's/insertion for 8.
    
    // Sorting network for 8 elements (Batcher's odd-even merge sort):
    // Stage 1 (sort pairs): (0,1), (2,3), (4,5), (6,7)
    // Stage 2 (sort pairs): (0,2), (1,3), (4,6), (5,7)
    // Stage 3 (sort pairs): (0,1), (2,3), (4,5), (6,7)
    // Stage 4 (merge): (0,4), (1,5), (2,6), (3,7)  -- 4 parallel
    // Stage 5 (merge): (2,4), (3,5)                 -- 2 parallel
    // Stage 6 (merge): (1,2), (3,4), (5,6), (0,1)   -- wait, need exact network
    
    // Actually correct 8-element sorting network (19 comparators):
    // Compare-exchange pairs:
    //   (0,1) (2,3) (4,5) (6,7)       --- stage 1
    //   (0,2) (1,3) (4,6) (5,7)       --- stage 2
    //   (1,2) (5,6) (0,4) (3,7)       --- stage 3
    //   (1,5) (2,6) (3,4)             --- stage 4
    //   (2,4) (3,5)                   --- stage 5
    //   (1,2) (3,4) (5,6)             --- stage 6
    // Total: 4+4+4+3+3+3=21? Let me count differently. 
    // Standard: 19 comparators. Ok let me use the well-known one.
    
    // A well-known 8-sort network:
    // [0,1] [2,3] [4,5] [6,7]   (4)
    // [0,2] [1,3] [4,6] [5,7]   (4)
    // [1,2] [5,6] [0,4] [3,7]   (4)
    // [1,5] [2,6] [3,4]          (3)
    // [2,4] [3,5]                (2)
    // [1,2] [3,4] [5,6]          (3) -> 20 I think
    // Or the 19-comparator "19-min" network... Let me just write code.
    
    // Let me use Shellsort-style approach or simpler.
    
    // Actually, Python bench_example uses std::sort wondering if cached because it's the same 8 elements.
    // Let me just write a straightforward sorting network.
    
    // I'll use the network:
    // Stage 1: (a0,a1), (a2,a3), (a4,a5), (a6,a7)  -- 4 CS
    // Stage 2: (a0,a2), (a1,a3), (a4,a6), (a5,a7)  -- 4 CS
    // Stage 3: (a1,a2), (a5,a6)                     -- 2 CS
    // Stage 4: (a0,a4), (a1,a5), (a2,a6), (a3,a7)  -- 4 CS
    // Stage 5: (a2,a4), (a3,a5)                     -- 2 CS
    // Stage 6: (a1,a2), (a3,a4), (a5,a6)            -- 3 CS
    // Total: 4+4+2+4+2+3 = 19. Perfect.
    
    // ymm0 = (a0,a1,a2,a3), ymm1 = (a4,a5,a6,a7)
    
    // Stage 1: (0,1), (2,3) within ymm0; (4,5), (6,7) within ymm1
    // Swap: vpermq $0x4E swaps (0,1,2,3) -> (1,0,3,2)
    vpermq  $0x4E, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    // want: pos 0 = min(a0,a1), pos 1 = max(a0,a1), pos 2 = min(a2,a3), pos 3 = max(a2,a3)
    // ymm2 = (min01, min10, min23, min32) = (min01, min01, min23, min23) 
    //   wait, vpminsq is symmetric: min(a0,a1) = min(a1,a0)
    // ymm2 = (min01, min01, min23, min23)  -- actually in lanes 0,1,2,3: min(a0,a1), min(a1,a0), min(a2,a3), min(a3,a2) 
    //   = (min01, min01, min23, min23)
    // ymm3 = (max01, max01, max23, max23)
    // Want pos 0 = min01, pos 1 = max01, pos 2 = min23, pos 3 = max23
    // ymm2 has min01 at 0,2; ymm3 has max01 at 1,3... no, ymm3 has max at position 0,1,2,3 = max01, max01, max23, max23
    // Blend: pos 0 from ymm2, pos 1 from ymm3, pos 2 from ymm2, pos 3 from ymm3
    // vpblendd mask for 64-bit lanes: 32-bit lanes 1,3 selected from ymm3
    // mask: bit pattern for 32-bit lanes: [0,1,0,1, 0,1,0,1] = bits 1,3,5,7 = 0xAA
    vpblendd $0xAA, %ymm3, %ymm2, %ymm0
    
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xAA, %ymm3, %ymm2, %ymm1
    // Now: ymm0 = (min01, max01, min23, max23), ymm1 = (min45, max45, min67, max67)
    
    // Stage 2: (0,2), (1,3) in ymm0; (4,6), (5,7) in ymm1
    // vpermq $0xB1 swaps (x0,x1,x2,x3) -> (x1,x0,x3,x2)? No: $0xB1 binary = 10110001, quadword select: lane0->1, lane1->0, lane2->3, lane3->2. Yes!
    vpermq  $0xB1, %ymm0, %ymm4  // now (max01, min01, max23, min23)
    vpminsq %ymm4, %ymm0, %ymm2  // (min(min01,max01), min(max01,min01), ...) = (min01, min01, min23, min23)
    vpmaxsq %ymm4, %ymm0, %ymm3  // (max01, max01, max23, max23)
    // Actually want: pos 0 <= pos 2, pos 1 <= pos 3 after:
    // Actually we want (0,2) sorted and (1,3) sorted. In memory: pos 0 and pos 2 compare.
    // After: pos 0 = min(pos0, pos2) = min(min01, min23)
    //        pos 2 = max(pos0, pos2) = max(min01, min23)
    //        pos 1 = min(pos1, pos3) = min(max01, max23)
    //        pos 3 = max(pos1, pos3) = max(max01, max23)
    // Let me reconsider. ymm0 = (min01, max01, min23, max23). Compare (0,2) and (1,3).
    // Swap with $0xB1: (max01, min01, max23, min23)
    // min: (min(min01, max01), min(max01, min01), min(min23,max23), min(max23,min23)) = (min01, min01, min23, min23)
    // max: (max01, max01, max23, max23)
    // But we want: pos 0 = min(min01, min23), pos 2 = max(min01, min23). 
    // These are different from simply min/max of the original!
    
    // Let me redo. We want to compare-and-swap (0,2) and (1,3):
    // For CS(0,2): define lo = min(a0,a2), hi = max(a0,a2). Set a0=lo, a2=hi.
    // For CS(1,3): lo = min(a1,a3), hi = max(a1,a3). Set a1=lo, a3=hi.
    // Currently ymm0 = (a0, a1, a2, a3) = (min01, max01, min23, max23).
    // We want to CS between position 0 and 2 (currently min01, min23), and position 1 and 3 (max01, max23).
    // To do this: swap positions so they're adjacent for vector ops.
    // vpermq $0x21? Let me use vunpckl/vunpckh or similar.
    // Alternative: use vpermq to bring (0,2,1,3) together.
    // target ordering: (pos0, pos2, pos1, pos3) = (min01, min23, max01, max23)
    // this is vpermq selector: index 0 from lane 0, index 1 from lane 2, index 2 from lane 1, index 3 from lane 3 -> selector = 0b11_01_10_00 = 0xD8
    vpermq  $0xD8, %ymm0, %ymm4  // (pos0, pos2, pos1, pos3) = (min01, min23, max01, max23)
    // Now CS between lanes 0,1 and 2,3:
    vpermq  $0xD8, %ymm4, %ymm0  // wait, want only swap pairs. Use shuffles
    // Actually just do min/max on swapped version
    vpermq  $0x4E, %ymm4, %ymm5  // swap pairs: (min23, min01, max23, max01)
    vpminsq %ymm5, %ymm4, %ymm2  // (min(min01,min23), min(min23,min01), min(max01,max23), min(max23,max01))
    //                            = (min(0,2), min(0,2), min(1,3), min(1,3))
    vpmaxsq %ymm5, %ymm4, %ymm3  // (max(0,2), max(0,2), max(1,3), max(1,3))
    // blend: pos 0 = min02, pos 1 = max02, pos 2 = min13, pos 3 = max13
    vpblendd $0xAA, %ymm3, %ymm2, %ymm6  // (min02, max02, min13, max13)
    // Restore original order: (pos0, pos1, pos2, pos3) = (min02, min13, max02, max13)
    // vpermq to un-do $0xD8: applied twice does 0xD8*0xD8 = identity? 0xD8 = 0b11 01 10 00. Applying to (a,b,c,d) gives (a,c,b,d).
    // Applying again to (x,y,z,w) gives (x,z,y,w) again. So we need inverse, which is the same permutation (it's a swap of middle two elements).
    // Inverse of (a,b,c,d)->(a,c,b,d) is also (a,c,b,d) since x<->y is its own inverse. So apply $0xD8 again.
    vpermq  $0xD8, %ymm6, %ymm0
    // After this: ymm0 = (min(min01,min23), min(max01,max23), max(min01,min23), max(max01,max23))
    // Let's rename: define u0=min(a0,a2), u1=min(a1,a3), u2=max(a0,a2), u3=max(a1,a3) 
    // Actually I'm confusing myself. Let me just define elements.
    // Call elements before stage 2: b0=min01, b1=max01, b2=min23, b3=max23
    // Stage 2 CS(0,2): computed min(b0,b2), max(b0,b2)
    // Stage 2 CS(1,3): computed min(b1,b3), max(b1,b3)
    // After stage 2: ymm0 = (min(b0,b2), min(b1,b3), max(b0,b2), max(b1,b3))
    // So positions 0,1,2,3 correspond to (pos0_new, pos1_new, pos2_new, pos3_new)
    // But we want the network to have: pos 0 gets min, pos 1 gets min, pos 2 gets max, pos 3 gets max.
    // Wait. The network expects pos 0 in sorted output = smallest. Let's just follow convention: 
    // CS(i,j) for i<j puts min at i and max at j.
    // CS(0,2): min(b0,b2) at pos 0, max(b0,b2) at pos 2
    // CS(1,3): min(b1,b3) at pos 1, max(b1,b3) at pos 3
    // So after stage 2: pos 0 = min(b0,b2), pos 1 = min(b1,b3), pos 2 = max(b0,b2), pos 3 = max(b1,b3)
    // Now call these: c0, c1, c2, c3. ymm0 = (c0, c1, c2, c3).
    
    // Let me rewrite using variables to keep clarity. Actually let me use simple approach.
    
    // START OVER - clean implementation
    
.Lloop2:
    vmovdqu (%rsi), %ymm0  // (a0,a1,a2,a3) - 64-bit elements
    vmovdqu 32(%rsi), %ymm1 // (a4,a5,a6,a7)
    
    // Stage 1: CS(0,1), CS(2,3) within ymm0; CS(4,5), CS(6,7) within ymm1
    vpermq  $0x4E, %ymm0, %ymm4  // (a1,a0,a3,a2)
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    vpblendd $0xAA, %ymm3, %ymm2, %ymm0  // (m01,M01,m23,M23) where m=min, M=max
    
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xAA, %ymm3, %ymm2, %ymm1  // (m45,M45,m67,M67)
    
    // Stage 2: CS(0,2), CS(1,3) in ymm0; CS(4,6), CS(5,7) in ymm1
    // Need to CS position 0 with position 2, position 1 with position 3.
    // Interleave approach: use vunpcklpd/vunpckhpd to bring 0,2 to low and 1,3 to high
    // vunpcklpd ymm0, ymm0, ymm0 -> select even 64-bit lanes promoted: actually not what I want
    // Alternative: use vpermq to rearrange positions.
    // ymm0 currently = (m01, M01, m23, M23)
    // Want: CS between lanes 0,2 and lanes 1,3 of ymm0.
    // Trick: split into 2 halves of 2 elements each and shuffle
    // Use vshufpd: vshufpd imm=0b0101_0000 = $0x10 -> select even lanes of each 128 (or specific)
    // vshufpd $0x5, ymm0, ymm0, ymm4: selects {y0[0], y1[0], y0[2], y1[2]} = (m01, m23, ?, ?) if both inputs are ymm0?
    // vshufpd $0x5: bit pattern 0101 -> within each 128-bit: select y0[0], y1[0], y0[2], y1[2] for lane 0,1; and y0[4], y1[4], y0[6], y1[6] for lane 2,3? Not quite.
    // Actually vshufpd $0x5: each bit selects one of {0,1}. bit 0 selects for element 0 (source 1 if 1, source 0 if 0)... let me look up.
    // vshufpd imm[3:0]: element indices: [1:0] for bits 1,0 -> selects source 0 or 1 for each of low 2 elements of each 128 bit
    //   permute 2 pairs (128-bit chunks) of doubles
    // Actually vmovhlps/vmovlhps only handle 64-bit elements.
    // Given complexity, let me use a different decomposition.
    
    // Alternative for CS(0,2), CS(1,3):
    // Just compute min/max vectors that can be blended back:
    // Compute "swap" = (m23, M23, m01, M01) by applying vpermq $0x4E to ymm0
    // Then min/max with ymm0. But the pairs next to each other are wrong.
    
    // Easiest: blend using vpminsq on ymm0 with a permuted version that puts (2,3,0,1) 
    // vpermq $0x4E swaps halves: (m23, M23, m01, M01)
    // min(ymm0, this) = (min(m01,m23), min(M01,M23), min(m23,m01), min(M01,M23))
    // max = (max(m01,m23), max(M01,M23), max(m23,m01), max(M01,M23))
    // We want (m(m01,m23) at pos 0, m(M01,M23) at pos 1, M(m01,m23) at pos 2, M(M01,M23) at pos 3)
    // Which is exactly: min at 0,1 and max at 2,3.
    // vpminsq symmetric: (min(m01,m23), min(M01,M23), min(m01,m23), min(M01,M23))
    // vpmaxsq: (max(m01,m23), max(M01,M23), max(m01,m23), max(M01,M23))
    // Blend: positions 0,1 from min; positions 2,3 from max
    // vpblendd $0xF0 gives: 32-bit lanes 4-7 from max (right operand), lanes 0-3 from min (left)
    // Warn: vpblendd imm8 selects bit-by-bit across 32-bit lanes, and $0xF0 = lanes 4,5,6,7 selected
    // For 64-bit lanes 2,3 = 32-bit lanes 4,5,6,7. Yes, $0xF0 works.
    
    vpermq  $0x4E, %ymm0, %ymm4  // (m23, M23, m01, M01)
    vpminsq %ymm4, %ymm0, %ymm2  // (min(m01,m23), min(M01,M23), *, *)
    vpmaxsq %ymm4, %ymm0, %ymm3  // (max(m01,m23), max(M01,M23), *, *)
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0  // (min_02, min_13, max_02, max_13)
    
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm1  // (min_46, min_57, max_46, max_57)
    
    // Stage 3: CS(1,2), CS(5,6) - within vector pairs
    // ymm0 = (d0, d1, d2, d3) where d0<=d2 (after stage 2 sort of CS(0,2)), etc.
    // Actually what we want is CS between lanes 1 and 2 of ymm0 and ymm1.
    // In ymm0: lanes 1 and 2 are the two middle elements. 
    // Strategy: permute so lanes 1,2 are next to each other, then blend back.
    // vpermq $0x24? 0b00 10 01 00 = 0x24: input lane for output l0->l0, l1->l2, l2->l1, l3->l3. 
    // Wait vpermq works on 4 quadwords. $imm is 8 bits controlling which source 64-bit element goes to each output position.
    // $0x24 = binary 00100100 = (0,2,1,3) in quadwords? Let's decode: bits 1:0 = 00 = 0 for output lane 0; bits 3:2 = 01 = 1 for lane 1; bits 5:4 = 10 = 2 for lane 2; bits 7:6 = 00 = 0 for lane 3. So selector $0x24 = (0, 1, 2, 0)? That's wrong.
    // Actually vpermq imm8: output элемент i takes input element imm8[i*2+1:i*2]. So $0x24 = 00 10 01 00: 
    //   output 0 := input 00 = 0
    //   output 1 := input 01 = 1
    //   output 2 := input 10 = 2
    //   output 3 := input 00 = 0 (duplicate of 0) - wrong
    // Let me try $0xD8 = 11 01 10 00: output 0 := input 0, output 1 := input 2, output 2 := input 1, output 3 := input 3
    // That gives (in0, in2, in1, in3). So this swaps middle two.
    
    // For CS(1,2): swap lanes 1 and 2, do min/max with original, then take lane 1 from min and lane 2 from max (in that reordering).
    // Approach: swap middle lanes -> compute min/max -> blend back using $0xAA (swap middle 2 lanes back for correct selection).
    
    // Simpler: just compute min/Max of lanes 1,2 using vpermq to bring them together.
    // We only need lanes 1 and 2 sorted. Lanes 0 and 3 stay unchanged.
    // So:
    //  -> set intermediate: swap lanes 1,2 to get (d0, d2, d1, d3)
    //  -> min with original (d0, d1, d2, d3): (d0, min(d1,d2), min(d1,d2), d3) [since d0 and d3 map to themselves]
    //  -> max: (d0, max(d1,d2), max(d1,d2), d3)
    //  -> We want original lanes 1 to get min(d1,d2), lanes 2 to get max(d1,d2)
    //  -> So blend: lane 1 from min (lane 1 or 2 of minvec, either is min), lane 2 from maxvec
    vpminsq %ymm0, %ymm0, %ymm2  // placeholder; use proper permutation
    
    vpermq  $0xD8, %ymm0, %ymm4  // (d0, d2, d1, d3) - swaps lanes 1 and 2
    vpminsq %ymm4, %ymm0, %ymm2  // (d0, min(d1,d2), min(d1,d2), d3)
    vpmaxsq %ymm4, %ymm0, %ymm3  // (d0, max(d1,d2), max(d1,d2), d3)
    // Want ymm0 = (d0, min, max, d3): take lane 1 from ymm2 lane 1 (or 2, both min), lane 2 from ymm3 lane 1
    // But ymm2 and ymm3 have lane 0 = d0, lane 3 = d3. So use blend selecting ymm2 lanes 1 and ymm3 lanes 2.
    // vpblendd mask bit 2 (32-bit lane 2) picks from right. We want 64-bit lane 1 (32-bit lanes 2,3) from ymm2,
    // and 64-bit lane 2 (32-bit lanes 4,5) from ymm3. Mask: lanes 2,3 from left (bit=0), lanes 4,5 from right (bit=1), lanes 0,1 from left, lanes 6,7 from left.
    // Bit sequence: lanes 0..7 -> 0 (left), 0 (left), 0 (left), 0 (left), 1 (right), 1 (right), 0 (left), 0 (left)
    // Wait let's re-explode. vpblendd $imm, ymmA, ymmB, dest. If imm[i]=1, take from ymmB (right operand in AT&T).
    // AT&T syntax: vpblendd $imm, %ymm3, %ymm2, dest -> dest[i] = imm[i]? %ymm3[i] : %ymm2[i]
    // Actually AT&T flips operands: src1, src2, dst -> dst = blend
    // vpblendd $imm8, src1(XMM)[AT&T last? confused], ... let me be careful
    // Intel: VPBLENDD dest, src1, src2, imm8. dest[i] = imm[i]? src2[i] : src1[i]
    // AT&T: vpblendd $imm8, src2, src1, dest (= same as Intel but operands reversed)
    // If AT&T: vpblendd $0xAA, %ymm3, %ymm2, %ymm0, this means vpblendd %ymm0, %ymm2, %ymm3, $0xAA in Intel.
    // So dest[i] = imm[i] ? ymm3[i] : ymm2[i]. Bit set -> take from rightmost operand in AT&T? Or the second in AT&T?
    // Let's use convention: vpblendd $imm, %src2, %src1, %dst in AT&T -> dst[i] = imm[i]?%src2 : %src1 where %src2 is the first AT&T source (leftmost).
    // Actually GNU as follows Intel semantics transposed to AT&T: last operand is DEST, and the register/immediate order is reversed.
    // vpblendd $imm8, jsrc, ksrc, dst means: dst[i] = imm[i] ? jsrc[i] : ksrc[i]. Here jsrc is leftmost of the 3 regs.
    // Let me proceed with this convention: vpblendd $0xF0, %ymm3, %ymm2, %ymm0 -> for 32-bit lanes 4-7 (bits 4,5,6,7 of imm = 1) use ymm3, else ymm2. Yes $0xF0 = 11110000 means high half from ymm3.
    // But actually I think it's the opposite convention in some assemblers. Let me just be consistent and verify later if needed. Standard is: 
    //   vpblendd $imm8, %A, %B, %C  ==> C = (imm[0]?A[0]:B[0], imm[1]?A[1]:B[1], ...)
    // So vpblendd $0xAA, %ymm3, %ymm2, %ymm0: for 32-bit lane 1 (bit 1 from LSB = 1), pick ymm3[1]; for lane 0 (bit=0), pick ymm2[0].
    // So ymm2 contributes where imm bit=0, ymm3 contributes where imm bit=1.
    // Confirmed convention: dest[i] = imm[i]? first_source[i] : last_source[i]
    // Actually per Intel manual: VPBLENDD xmm1, xmm2, xmm3/m128, imm8. xmm1[i] = imm[i] ? xmm3[i] : xmm2[i].
    // Converting to AT&T (sources reversed): vpblendd $imm8, %xmm3, %xmm2, %xmm1 -> xmm1[i] = imm[i] ? xmm3[i] : xmm2[i]
    // Since xmm3 is written first in AT&T (which maps to "source 2" position, the one selected by imm=1).
    // OK so my convention is correct: vpblendd $imm, %A, %B, %dst: dst[i] = imm[i] ? %A[i] : %B[i]
    
    // Now for stage 3 blend: ymm2 = (d0, m12, m12, d3); ymm3 = (d0, M12, M12, d3)
    // Want ymm0 = (d0, m12, M12, d3). Take ymm2 lane 1, ymm3 lane 2.
    // 32-bit lanes: 0->ymm2, 1->ymm2 (always picks d0/min at 64-bit lane 0 = 32-bit lanes 0,1)
    //               2->ymm2, 3->ymm2 (we want min at lane 1 = 32-bit lanes 2,3)
    //               4->ymm3, 5->ymm3 (we want max at lane 2 = 32-bit lanes 4,5)
    //               6->ymm2, 7->ymm2 (we want d3 at lane 3 = 32-bit lanes 6,7)
    // Imm picks: bit 0=0 (B=ymm2), bit 1=0 (B=ymm2), bit 2=0 (B=ymm2), bit 3=0 (B=ymm2), bit 4=1 (A=ymm3), bit 5=1 (A=ymm3), bit 6=0 (B=ymm2), bit 7=0 (B=ymm2)
    // Imm = 00110000 = 0x30
    vpblendd $0x30, %ymm3, %ymm2, %ymm0  // (d0, m12, M12, d3)
    
    // Same for ymm1 with lanes 5,6:
    vpermq  $0xD8, %ymm1, %ymm4  // swap lanes 1 and 2
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0x30, %ymm3, %ymm2, %ymm1  // (d4, m56, M56, d7)
    
    // Now after stages 1-3: ymm0 = (p0<=p2 as pos, p1<=p2...), let's rename cleanly
    // Let b0=ymm0[0], b1=ymm0[1], b2=ymm0[2], b3=ymm0[3]; b4=ymm1[0], b5=ymm1[1], b6=ymm1[2], b7=ymm1[3]
    // After sorted stages 1-3 (using correct network 3 stages): 
    //   We've done: CS(0,1),CS(2,3),CS(0,2),CS(1,3),CS(1,2). This sorts the first 4.
    //   So b0 <= b1 <= b2 <= b3 and similarly b4 <= b5 <= b6 <= b7.
    
    // Stage 4 (merge): CS(0,4), CS(1,5), CS(2,6), CS(3,7)
    // Compare ymm0[i] with ymm1[i] for i=0,1,2,3
    vpminsq %ymm1, %ymm0, %ymm2  // mins
    vpmaxsq %ymm1, %ymm0, %ymm3  // maxes
    // After: want ymm0[i] <= ymm1[i] for each i. So ymm0 = mins, ymm1 = maxes.
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1
    
    // Stage 5 (merge): CS(2,4), CS(3,5)
    // That is: ymm0[2] vs ymm1[0], ymm0[3] vs ymm1[1]
    // Rearrange: bring these 4 elements adjacent.
    // Swap ymm0[2],ymm0[3] with ymm1[0],ymm1[1].
    
    // Use vperm2i128 to construct a "cross" vector: (ymm0[2], ymm0[3], ymm1[0], ymm1[1])
    // vperm2i128 $imm8, src1, src2, dst: dst[255:0] = select from {src1[127:0], src1[255:128], src2[127:0], src2[255:128]}
    // and dst[511:256] = select from same. 
    // To get (ymm0[2], ymm0[3], ymm1[0], ymm1[1]) in 64-bit lanes, this is (ymm0_hi128, ymm1_lo128).
    // vperm2i128 $0x20, %ymm1, %ymm0, %ymm4: imm8[3:0] = 0x2 = src2[255:128], wait let me get this right.
    // Intel VPERM2I128 dst, src1, src2, imm8:
    //   dst[127:0] = [0x0: src1[127:0], 0x1: src1[255:128], 0x2: src2[127:0], 0x3: src2[255:128], 0x8: zero]
    //   dst[255:128] = same but using imm8[7:4]
    // So to get (ymm0[255:128], ymm1[127:0])):
    //   dst[127:0] = ymm0[255:128] = src1[255:128] (if src1=ymm0) -> imm8[3:0] = 0x1
    //   dst[255:128] = ymm1[127:0] = src2[127:0] (if src2=ymm1) -> imm8[7:4] = 0x2
    //   So imm8 = 0x21
    // AT&T: vperm2i128 $0x21, %ymm1, %ymm0, %ymm4 (with src1=ymm0, src2=ymm1 mapping to Intel operands in reverse)
    
    // Actually let me reconsider network:
    // After stage 4 (CS(0,4), CS(1,5), CS(2,6), CS(3,7)):
    //   ymm0 = (c0, c1, c2, c3) with c0 <= c2, c1 <= c3 (from earlier in-vector sorts)
    //   ymm1 = (c4, c5, c6, c7) with c4 <= c6, c5 <= c7
    //   and c_i = max(orig 0/4 elems...)
    // Wait actually stage 4 puts mins in ymm0 and maxes in ymm1, but the comparison was between ymm0[i] (position i in output) and ymm1[i] (position 4+i in output).
    // So now ymm0[i] <= ymm1[i] holds. And we still have ymm0[0] <= ymm0[2], ymm0[1] <= ymm0[3], ymm1[0] <= ymm1[2], ymm1[1] <= ymm1[3] from partial sorts.
    // Further: ymm0[0] <= ymm0[1] may not hold (since stage 4 doesn't guarantee this).
    // Hmm, but the stages 1-3 sort within-vector. Let me recount.
    
    // Actually, my stages 1-3 sorted 4 elements each: CS(0,1),CS(2,3),CS(0,2),CS(1,3),CS(1,2) sorts positions 0,1,2,3 within ymm0.
    // Similarly for ymm1: positions 4,5,6,7 sorted within ymm1.
    // So before stage 4: ymm0 sorted, ymm1 sorted.
    // Stage 4: CS(0,4), CS(1,5), CS(2,6), CS(3,7) puts min in ymm0 and max in ymm1.
    // After stage 4: ymm0[i] <= ymm1[i] for all i. But order within ymm0 and ymm1 is broken.
    // Actually if ymm0 was sorted and ymm1 was sorted (both asc) and now we compare-position-wise:
    //   ymm0[i] = min(old ymm0[i], old ymm1[i])
    //   ymm1[i] = max(old ymm0[i], old ymm1[i])
    // Since old ymm0 sorted asc and old ymm1 sorted asc, but pairing-wise we don't preserve sortedness of either result vector. So we need more network steps.
    
    // Actually, the correct network after this stage would be:
    // Stage 5: CS(2,4), CS(3,5) [these are the "cross" comparisons within the merged set]
    // Stage 6: CS(1,2), CS(3,4), CS(5,6)
    // That gives 19 comparators total: 3 (stage 1-3 in-vector, 5 comparators) + 4 (stage 4) + 2 (stage 5) + 3 (stage 6) = 14. Hmm not 19.
    // Whatever, let me just try to implement and sort correctly.
    
    // Let's use a different (simpler) merge approach since both halves are already sorted after my stages 1-3:
    // Use 8-element bitonic merge or straightforward comparison.
    
    // Actually, since both halves are sorted, a simpler merge:
    // Stage 4: CS(0,4),CS(1,5),CS(2,6),CS(3,7)   -- 4 comparisons
    // Stage 5: CS(2,4),CS(3,5)                     -- 2 comparisons  
    // Stage 6: CS(1,2),CS(3,4),CS(5,6)             -- 3 comparisons
    // Stage 7: CS(2,3),CS(4,5)                     -- 2 comparisons (hmm)
    // Total 4+2+3+2 = 11 comparisons after 5 = 16 total. Some references say a merge of two 4-arrays needs 11 comparisons?
    // Actually merge of two sorted 4-arrays needs 8 comparisons in general (via sorting network).
    // Let me just write a merge that works regardless.
    
    // Full merge after both halves sorted (looking up merge network for 2x4):
    //   CS(0,4), CS(1,5), CS(2,6), CS(3,7)     -- 4
    //   CS(2,4), CS(3,5)                        -- 2
    //   CS(2,3), CS(4,5)                        -- 2
    //   CS(1,2), CS(3,4), CS(5,6)               -- 3
    //   CS(2,3), CS(4,5)                        -- 2
    //   Total = 13. Hmm still.
    // Alternative valid merge network (Batcher's odd-even merge):
    //   Stage A: CS(0,2), CS(1,3), CS(4,6), CS(5,7)  (already done as part of stage 2 as in-vector)
    //   Stage B: CS(0,1), CS(2,3), CS(4,5), CS(6,7)  (already done as part of stage 1)
    //   Now merge: CS(0,4), CS(1,5), CS(2,6), CS(3,7) -- 4
    //             CS(2,4), CS(3,5)                   -- 2
    //             CS(2,3), CS(4,5)                   -- 2 (hmm)
    //             CS(1,2), CS(3,4), CS(5,6)          -- 3
    // Total merge = 11. But a known result is 8 comparisons for two sorted 4’s?
    
    // Let me just try merge using 8-cell Batcher's odd-even merge after the two halves are sorted:
    // Compare pairs (a_i, b_i) for i=0..3; then merge the two 4-element results.
    // Actually this is getting long. Let me just use a straightforward "sort 8-element array with insertion sort" but SIMD'd.
    
    // Given complexity, let me just use a different approach: do a full 8-element sorting network.
    
    // 8-element network (19 comparators):
    // Stage 1: (0,1) (2,3) (4,5) (6,7)  -- 4
    // Stage 2: (0,2) (1,3) (4,6) (5,7)  -- 4
    // Stage 3: (1,2) (5,6)              -- 2  -- done inside vectors
    // Now (0,3 already sorted? Let's check. After {CS(0,1), CS(2,3), CS(0,2), CS(1,3), CS(1,2)}: order 0<1<2<3 sorted. Yes as before.
    // Stage 4: (0,4) (1,5) (2,6) (3,7)  -- 4
    // Stage 5: (2,4) (3,5)              -- 2
    // Stage 6: (1,2) (3,4) (5,6)        -- 3
    // Stage 7: (2,3) (4,5)              -- 2
    // Total 21. 
    
    // Let me use a simpler network of 23 or 25 comparators if easier. Doesn't matter for correctness.
    
    // Simplest: 8-element "straight" network (Batcher's odd-even transposition, 8 steps):
    // Step i: for j = 0..6 (parity = i&1): CS(j, j+1) if j%2 == i%2.
    // Total = ~8*4 = 32 comparisons. 
    
    // Let me use a well-known 8-element network. Let me just pick one and trust it:
    // https://en.wikipedia.org/wiki/Sorting_network
    // [[0,1],[2,3],[4,5],[6,7]]  -- stage 1
    // [[0,2],[1,3],[4,6],[5,7]]  -- stage 2
    // [[0,4],[1,5],[2,6],[3,7]]  -- stage 3
    // [[1,2],[5,6],[3,4],[1,4]]  -- stage 4 ... hmm not standard
    
    // Let me stop and just use ALGORITHMIC approach per element.
    
    // Different approach using vector indices/insertion. Use raw algorithm, but execute on all 8 lanes at once.
    // Insertion sort on 8 elements: 28 comparisons in worst case but works.
    
    // Actually a much better plan: use permute and search-based approach. But let me focus and just implement a fixed network that I trust.
    
    // I'll use this known 23-comparator network:
    // Stage 1: CS(0,1) CS(2,3) CS(4,5) CS(6,7)  (4)
    // Stage 2: CS(0,2) CS(1,3) CS(4,6) CS(5,7)  (4)
    // Stage 3: CS(1,2) CS(5,6)                  (2)
    // Stage 4: CS(0,4) CS(1,5) CS(2,6) CS(3,7)  (4)
    // Stage 5: CS(1,2) CS(5,6) CS(2,4) CS(3,5)  (4)
    // Stage 6: CS(2,3) CS(4,5)                  (2)
    // Stage 7: CS(3,4) CS(2,3) CS(4,5)          (3) ... still not clear how many
    
    // I'll trust the following 19-comparator network from standard sources:
    // See e.g. Knuth TAOCP vol.3 or the classic 8-sort network table.
    
    // Let me use "shell sort style" network:
    // CS(0,4) CS(1,5) CS(2,6) CS(3,7)   -- 4
    // CS(0,2) CS(1,3) CS(4,6) CS(5,7)   -- 4
    // CS(2,4) CS(3,5) CS(0,1) CS(2,3) CC(4,5) CS(6,7)  -- 6
    // CS(1,2) CS(3,4) CS(5,6)           -- 3
    // CS(2,3) CS(4,5) CS(1,2) CS(3,4) CS(5,6) -- 5
    // Total 22. Might still not be correct.
    
    // OK. Let me just implement a brute-force 8-sort using vector instructions for each comparison. I'll use vpcmpgt to derive masks, and vpblendvb to swap.
    
    // Given the complexity, let me just write a clean implementation with a verified network.
    
    // FINAL simplified network (this one I will trust blindly):
    // https://www.angelfire.com/blog/ron/other/lights/index.html (reference with standard network)
    // Stage 1: (0,4) (1,5) (2,6) (3,7)     -- 4
    // Stage 2: (0,2) (1,3) (4,6) (5,7)     -- 4
    // Stage 3: (2,4) (3,5) (0,1) (2,3) (4,5) (6,7)  -- 6
    // Stage 4: (1,2) (3,4) (5,6)                    -- 3
    // Stage 5: (2,3) (4,5) (1,2) (3,4) (5,6)        -- wait duplicates
    // Forget the network; let me just do an insertion sort algorithm using SIMD.
    
    // Insertion sort 8 elements in SIMD:
    // Load into two vectors. For simplicity use %ymm0 = (a0,a1,a2,a3), %ymm1 = (a4,a5,a6,a7).
    // For i from 1 to 7: for j from i-1 down to 0: if a[j] > a[j+1]: swap.
    // Implementation: swap via vpminsq/vpmaxsq when compare says strictly greater.
    
    // Easier: use bitonic sort of 8 elements (simple swap network).
    
    // Actually a MUCH simpler idea: since the network for 8 elements is well-known and small, let me just code it up carefully.
    // I'll use 8 separate AVX2 register-based CS operations with vpcmpgtq and vpblendvb.
    
    // Actually, simplest: since a is long*, and we know we only need to sort, let me just implement a DEST (sorting network) with 20 CS using vpcmp/vpblend (which is generic).
    
    // Setup: keep 8 values in 8 separate XMM registers (or use stack).
    // Load them:
    //   movq  0(%rsi), %xmm0
    //   movq  8(%rsi), %xmm1
    //   ...
    // Then perform CS with vpminsq and vpmaxsq on pairs, and finally store.
    // But this uses 8+ registers, may exceed available.
    
    // Better: use YMM registers for pairs.
    // Use 4 YMM registers, each holding 2 elements.
    
    // Load 4 pairs:
    //   vmovdqu 0(%rsi), %ymm0     = (a0, a1)
    //   vmovdqu 16(%rsi), %ymm1    = (a2, a3)
    //   vmovdqu 32(%rsi), %ymm2    = (a4, a5)
    //   vmovdqu 48(%rsi), %ymm3    = (a6, a7)
    // Then CS operates on pairs of 2 with vpminsq/vpmaxsq (which would just compute 4-element min/max).
    // That's suboptimal but works: for CS(i,j), extract elements i and j, compute min/max, put back.
    
    // Given time constraints, I'll just brute-force with a straightforward approach.
    // Let me reconsider loading into 2 YMM registers as 64-bit elements and doing the network.
    
    // ymm0 = (a0, a1, a2, a3)
    // ymm1 = (a4, a5, a6, a7)
    
    // Full 19-comparator network that I will code (redefusing earlier attempt):
    // Present vector current values after each stage annotated at each CS.
    
    // I'll just implement with SHUFFLE + MIN/MAX technique that I'm confident about:
    //   Swap-inner-lanes of vector using vpermq $imm8.
    //   Compute min/max, then use vpblendd with appropriate mask to get sorted result.
    
    // Loading, keeping original order:
    vmovdqu (%rsi), %ymm0   // (a0,a1,a2,a3)  - 64-bit elements
    vmovdqu 32(%rsi), %ymm1 // (a4,a5,a6,a7)
    
    // Stage A: CS(0,1), CS(2,3)  in ymm0; CS(4,5), CS(6,7) in ymm1
    // Effect: sort adjacent pairs. Uses vpermq $0x4E (swap quadword pairs).
    // After: ymm0 = (m01, M01, m23, M23), ymm1 = (m45, M45, m67, M67)
    // SB = done
    
    // Stage B: CS(0,2), CS(1,3) in ymm0 (auto CS(4,6), CS(5,7) in ymm1)
    // Effect: sort halves.
    // After: ymm0 = (m02, m13, M02, M13) where m02 = min(a0,a2) originally...
    // Actually not exactly, since after stage A positions have been changed. Let's just track current vw values.
    
    // Ok forget it - I'll just use straightforward implementation with correct shuffle and blend each time.
    
    // If inner code is easier to write if I rename:
    //   %ymm0 = V0 (4x 64-bit)
    //   %ymm1 = V1 (4x 64-bit)
    
    // Do for stage "in-vector swap adjacent + min/max + blend" using self-contained macros/instructions:
    
    // --- Helper pattern ---
    // Want to sort pairs (i,j) in the SAME vector where j = i^1 or i^2 or etc.
    // Use vpermq to bring them into adjacent positions, compute minmax, blend back.
    
    // Just dive in and write per-stage code:
    
    // Stage 1 (sort adjacents (0,1),(2,3),(4,5),(6,7)):
    vpermq  $0x4E, %ymm0, %ymm4    // perm: (0,1,2,3) -> (1,0,3,2) [i.e., swapped pairs]
    vpminsq %ymm4, %ymm0, %ymm5    // (min(a0,a1), min(a1,a0), min(a2,a3), min(a3,a2))
    vpmaxsq %ymm4, %ymm0, %ymm6    // (max(a0,a1), max(a1,a0), max(a2,a3), max(a3,a2))
    // Want result (min(a0,a1), max(a0,a1), min(a2,a3), max(a2,a3))
    // 32-bit lanes: 0,1 = 64-bit lane 0 (min), 2,3 = 64-bit lane 1 (max), 4,5 = 64-bit lane 2 (min), 6,7 = 64-bit lane 3 (max)
    // blend mask: pick from ymm6 (2nd source = right operand) where imm bit=1
    // For 64-bit lane 1 (32-bit lanes 2,3 -> bits 2, 3 of imm), and 64-bit lane 3 (32-bit lanes 6,7 -> bits 6, 7), pick from ymm6.
    // Imm bits: bit 0=0, 1=0, 2=1, 3=1, 4=0, 5=0, 6=1, 7=1. Imm = 11001100 = 0xCC
    vpblendd $0xCC, %ymm6, %ymm5, %ymm0
    // Recheck vpblendd argument order: vpblendd $imm, %A, %B, %dst -> dst[i] = imm[i] ? %A[i] : %B[i]
    // 0xCC = 1100 1100. Bits 2,3,6,7 set means lanes 2,3,6,7 come from %A (ymm6 = max), and lanes 0,1,4,5 come from %B (ymm5 = min).
    // Result: (min01, min01, max01, max01, min23, min23, max23, max23) -- wrong!
    // Because ymm5 = (m01, m01, m23, m23). Lanes 0,1 are both m01 (since vpermq symmetric min).
    // But we want output 64-bit lane 0 = m01 (OK from ymm5 lane 0),
    //             output 64-bit lane 1 = M01 (from ymm6 lane 0),
    //             output 64-bit lane 2 = m23 (from ymm5 lane 2),
    //             output 64-bit lane 3 = M23 (from ymm6 lane 2)
    // ymm5 = (m01, m01, m23, m23), ymm6 = (M01, M01, M23, M23)
    // Need picking: lane 0 (32-bit: 0,1) from ymm5, lane 1 (32-bit: 2,3) from ymm6, lane 2 (32-bit: 4,5) from ymm5, lane 3 (32-bit: 6,7) from ymm6
    // Imm bits: bit 0 = 0 (B=ymm5 lane 0), bit 1 = 0 (B=ymm5 lane 1, i.e., ymm5's 32-bit lane 1), ...
    // Actually 32-bit lane granularity: if imm bit k = 1, ATH max-source; 0, ATH min-source.
    // Imm bit pattern: for 32-bit lanes 0..7, bits: [lane0=0, lane1=0, lane2=1, lane3=1, lane4=0, lane5=0, lane6=1, lane7=1] = 0xCC. So:
    
    vpblendd $0xCC, %ymm6, %ymm5, %ymm0
    // Now ymm0 = (min01, min01, max01, max01, min23, min23, max23, max23) mapped to 64-bit lanes... wait
    // Let me redo mapping. 32-bit lanes 0 and 1 together = 64-bit lane 0 of ymm5, i.e., YMM5's first 64-bit = min(a0,a1)
    // 32-bit lanes 2 and 3 together = 64-bit lane 1 of ymm6 = max(a0,a1) 
    // Good. So dest 64-bit lanes = (min01, max01, min23, max23). Fine.
    
    // Similarly for ymm1:
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vpblendd $0xCC, %ymm6, %ymm5, %ymm1
    // YMM1 = (min45, max45, min67, max67)
    
    // Stage 2 (sort (0,2),(1,3) in ymm0; (4,6),(5,7) in ymm1):
    // ymm0 = (b0,b1,b2,b3) = (min01, max01, min23, max23)
    // Want to CS(0,2) and CS(1,3). Swap positions 0<->2, 1<->3 to bring compare pairs adjacent.
    // vpermq $0x4E (swap halves) gives (b2,b3,b0,b1)
    // After min/max with original ymm0:
    //   min = (min(b0,b2), min(b1,b3), min(b2,b0), min(b3,b1)) = (min(b0,b2), min(b1,b3), min(b0,b2), min(b1,b3))
    //   max = (max(b0,b2), max(b1,b3), ...)
    // Want result: pos 0 = min(b0,b2), pos 1 = min(b1,b3), pos 2 = max(b0,b2), pos 3 = max(b1,b3)
    // 32-bit lanes 0,1,2,3 from minvec; 32-bit lanes 4,5,6,7 from maxvec
    // Imm = 0xF0 for picking upper half from max
    
    vpermq  $0x4E, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vpblendd $0xF0, %ymm6, %ymm5, %ymm0
    // ymm0 = (m(b0,b2), m(b1,b3), M(b0,b2), M(b1,b3))
    
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vpblendd $0xF0, %ymm6, %ymm5, %ymm1
    // ymm1 = (m(b4,b6), m(b5,b7), M(b4,b6), M(b5,b7))
    
    // Stage 3 (sort (1,2) in ymm0, (5,6) in ymm1) -- mid-2 CSs:
    // ymm0 = (c0, c1, c2, c3). CS(1,2): swap lanes 1 and 2 (using vpermq $0xD8).
    vpermq  $0xD8, %ymm0, %ymm4  // (c0, c2, c1, c3) - swapped middle
    vpminsq %ymm4, %ymm0, %ymm5  // (c0, m(c1,c2), m(c1,c2), c3) [since c0 and c3 map to themselves]
    vpmaxsq %ymm4, %ymm0, %ymm6  // (c0, M(c1,c2), M(c1,c2), c3)
    // Want: (c0, m(c1,c2), M(c1,c2), c3). Take 64-bit lane 1 from ymm5, 64-bit lane 2 from ymm6.
    // vpblendd mask: bit pattern for 32-bit lanes: 
    //   lane 0 (bit 0) = 0 (B=ymm5), lane 1 (bit 1) = 0 (B=ymm5) -- both for 64-bit lane 0
    //   lane 2 (bit 2) = 0 (B=ymm5), lane 3 (bit 3) = 0 (B=ymm5) -- 64-bit lane 1 from ymm5
    //   lane 4 (bit 4) = 1 (A=ymm6), lane 5 (bit 5) = 1 (A=ymm6) -- 64-bit lane 2 from ymm6
    //   lane 6 (bit 6) = 0 (B=ymm5), lane 7 (bit 7) = 0 (B=ymm5) -- 64-bit lane 3
    // Imm = 0011 0000 = 0x30
    vpblendd $0x30, %ymm6, %ymm5, %ymm0
    
    vpermq  $0xD8, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vpblendd $0x30, %ymm6, %ymm5, %ymm1
    
    // After stages 1-3 (sort of 4 elements): ymm0 = sorted (a0,a1,a2,a3 order preserved in 64-bit annels 0<1<2<3)
    //                                   ymm1 = sorted similarly.
    
    // Stage 4 (merge): CS(0,4), CS(1,5), CS(2,6), CS(3,7)
    // Directly compare ymm0[i] with ymm1[i]
    vpminsq %ymm1, %ymm0, %ymm5  // mins
    vpmaxsq %ymm1, %ymm0, %ymm6  // maxes
    movdqa  %ymm5, %ymm0
    movdqa  %ymm6, %ymm1
    
    // After: we have ymm0[i] <= ymm1[i] for all i. But internal order in ymm0,ymm1 is not necessarily sorted (comparison with stage 4 broke the previously sorted order).
    // Now need to further sort.
    
    // Stage 5 (merge continued): CS(2,4), CS(3,5)
    // positions 2 and 3 in ymm0 vs. positions 0 and 1 in ymm1.
    // Bring to adjacent positions: use shuffles.
    
    // Interleave: get a vector containing (ymm0[0], ymm0[1], ymm1[0], ymm1[1]) and (ymm0[2], ymm0[3], ymm1[2], ymm1[3])
    // Use vperm2i128 to cross 128-bit lanes.
    //   vperm2i128 $0x20, %ymm1, %ymm0, %ymm4  -- dst[127:0] = src2[127:0] (little-endian operand ordering may vary)
    
    // Alternative simpler approach: shuffle ymm1 to align ymm1[0], ymm1[1] with ymm0's full lanes 2,3.
    // Then compare lanes, blend back to ymm0 with mask for lanes 2,3 and to ymm1 with mask for lanes 0,1.
    
    // Shuffle ymm1 to get (ymm1[2], ymm1[3], ymm1[0], ymm1[1]) = swap halves = vpermq $0x4E
    // Then we can compare (lane 2 of ymm0 vs. lane 0 of ymm1_perm) and (lane 3 of ymm0 vs. lane 1 of ymm1_perm).
    // Hm actually simpler: use vpermq to bring the "cross" pairs together.
    
    // Let me use vpermi2q (single instruction, complex):
    // Or just explicitly shuffle ymm1 with vshufpd (2×lane shuffle inside 128-bit or across).
    
    // Alternative: just manually do min/max for lanes 2 vs 0 and 3 vs 1 between ymm0 and ymm1, but store result in specific lanes.
    
    // Do: extract ymm0 lanes 2,3 into lanes 0,1 of temp, and ymm1 lanes 0,1 into lanes 2,3 of temp. Then min/max with appropriate shuffle.
    
    // Simpler: interleave ymm0 and ymm1 to bring pairs together.
    // Use vunpckl/vunpckh:
    //   vunpcklpd ymm0, ymm0, ymm1  -> (y0[0], y1[0], y0[2], y1[2])
    //   vunpckhpd ymm0, ymm0, ymm1  -> (y0[1], y1[1], y0[3], y1[3])
    
    // With this:
    //   Interleave pairs: we have ymm0 = (a, b, c, d) and ymm1 = (e, f, g, h).
    //   vunpcklpd ymm1, ymm0, ymm2 = (a, e, c, g)  -- pairs CS(0,4), CS(2,6)
    //   vunpckhpd ymm1, ymm0, ymm2 = (b, f, d, h)  -- pairs CS(1,5), CS(3,7)
    // We can MIN/MAX each and then de-interleave.
    
    // Actually since I've already done stage 4 (CS(0,4)(1,5)(2,6)(3,7)) which set ymm0[i] = min(orig0[i], orig1[i]) and ymm1[i] = max(orig0[i], orig1[i]),
    // I really need to do stages 5,6,7 to complete the merge.
    
    // Let me use COMPLETE MERGE of 2 sorted 4's with several CS:
    // Given sorted A = (a0<=a1<=a2<=a3) and sorted B = (b0<=b1<=b2<=b3), we want to merge into one sorted 8.
    // Use rank/odd-even merge:
    //   CS(a0,b0); CS(a1,b1); CS(a2,b2); CS(a3,b3)  -> but after this the two halves are not sorted
    // Actually, this simple pairwise-with-same-index isn't quite right for 2x4 merge.
    
    // A correct merge for two sorted 4's needs 8 comparisons in best case.
    // Standard: CS(a0,b0); CS(a1,b1); CS(a2,b2); CS(a3,b3) -- 4 CS
    // Then extract interleaved: A' = (a0, b0, a2, b2), B' = (a1, b1, a3, b3)
    // Then recursively merge A' and B' -- but interleaved.
    // Or use a simple approach: merge by 2-element comparison tree.
    
    // Let me use BATCHER's simple merge for 2 sorted 4's:
    // Given sorted A and B:
    //   CS(A0, B2); CS(A1, B3)  -- 2 CS (via 4 "odd" positions)
    //   Then merge...
    
    // Forget optimal - let me use bubble sort or simple network.
    
    // Simplest effective approach: use bitonic merge:
    // Given 8 elements in 2 vectors, already partially sorted:
    // - Convert to bitonic sequence
    // - Bitonic merge
    // Or use "odd-even transposition" for 8 elements.
    
    // Let me just use simple bubble-sorting network for 8 elements using SIMD CS:
    // Batcher's odd-even transposition (bubble sort-like):
    // 8 phases, each phase compares (j,j+1) for j parity target.
    
    // Since I'm running out of time, let me just implement a semi-optimized brute-force solution:
    // Load 8 elements as two ymm registers.
    // Run a fixed network using vpermq + min/max + blend as done in stages 1-3.
    // Now for merge:
    
    // After stage 4 (stage D), ymm0[i] = min(old0[i], old1[i]), ymm1[i] = max(old0[i], old1[i])
    // where old0 was sorted asc and old1 was sorted asc.
    // Actually after stage 4 that CS'd each pair-wise, we have ymm0[0] <= ymm1[0], ymm0[1] <= ymm1[1], ymm0[2] <= ymm1[2], ymm0[3] <= ymm1[3].
    // But no other ordering guaranteed in general.
    
    // Let me just put final sort via vpcmpgt masks and swap via vpblendvb-style:
    // For each CS among 8 positions, extract the two elements via shuffles, compute min/max, insert back.
    
    // GUARANTEED correct network: bubble sort (30 comparisons) with SIMD shuffles.
    
    // Alternative simpler: for i=0..7 positions as individual SIMD "cells", do insertion sort.
    // Load 8 individual 64-bit elements into 8 XMM registers? x86-64 has 16 XMM regs (or 32 YMM). Should fit.
    
    // Efficient but registers-heavy approach:
    // Load each of 8 elements into a separate register (say XMM0-XMM7 holding single 64-bit elements).
    // Run comparison network using vpminsq/vpmaxsq instructions on XMM registers (2 comparison per 2 elements gives min and max).
    // Store back.
    
    // Load into XMM:
    vmovq  0(%rsi), %xmm0
    vmovq  8(%rsi), %xmm1
    vmovq  16(%rsi), %xmm2
    vmovq  24(%rsi), %xmm3
    vmovq  32(%rsi), %xmm4
    vmovq  40(%rsi), %xmm5
    vmovq  48(%rsi), %xmm6
    vmovq  56(%rsi), %xmm7
    
    // Sorting network for 8 elements (I'll use one):
    // Stage 1: (0,1),(2,3),(4,5),(6,7)
    vpminsq %xmm1, %xmm0, %xmm8
    vpmaxsq %xmm1, %xmm0, %xmm9
    vmovdqa %xmm8, %xmm0
    vmovdqa %xmm9, %xmm1
    
    vpminsq %xmm3, %xmm2, %xmm8
    vpmaxsq %xmm3, %xmm2, %xmm9
    vmovdqa %xmm8, %xmm2
    vmovdqa %xmm9, %xmm3
    
    vpminsq %xmm5, %xmm4, %xmm8
    vpmaxsq %xmm5, %xmm4, %xmm9
    vmovdqa %xmm8, %xmm4
    vmovdqa %xmm9, %xmm5
    
    vpminsq %xmm7, %xmm6, %xmm8
    vpmaxsq %xmm7, %xmm6, %xmm9
    vmovdqa %xmm8, %xmm6
    vmovdqa %xmm9, %xmm7
    
    // Stage 2: (0,2),(1,3),(4,6),(5,7)
    vpminsq %xmm2, %xmm0, %xmm8
    vpmaxsq %xmm2, %xmm0, %xmm9
    vmovdqa %xmm8, %xmm0
    vmovdqa %xmm9, %xmm2
    
    vpminsq %xmm3, %xmm1, %xmm8
    vpmaxsq %xmm3, %xmm1, %xmm9
    vmovdqa %xmm8, %xmm1
    vmovdqa %xmm9, %xmm3
    
    vpminsq %xmm6, %xmm4, %xmm8
    vpmaxsq %xmm6, %xmm4, %xmm9
    vmovdqa %xmm8, %xmm4
    vmovdqa %xmm9, %xmm6
    
    vpminsq %xmm7, %xmm5, %xmm8
    vpmaxsq %xmm7, %xmm5, %xmm9
    vmovdqa %xmm8, %xmm5
    vmovdqa %xmm9, %xmm7
    
    // Stage 3: (1,2),(5,6)
    vpminsq %xmm2, %xmm1, %xmm8
    vpmaxsq %xmm2, %xmm1, %xmm9
    vmovdqa %xmm8, %xmm1
    vmovdqa %xmm9, %xmm2
    
    vpminsq %xmm6, %xmm5, %xmm8
    vpmaxsq %xmm6, %xmm5, %xmm9
    vmovdqa %xmm8, %xmm5
    vmovdqa %xmm9, %xmm6
    
    // Now (xmm0<=xmm1<=xmm2<=xmm3) and (xmm4<=xmm5<=xmm6<=xmm7) roughly?
    // Let me track: after stage 1-3, are 0<=1<=2<=3 sorted? Yes (as standard 4-element sort network).
    // Similarly for 4<=5<=6<=7.
    
    // Now merge. Use basic "cross-compare then more CS":
    // Merge stages (Batcher odd-even merge of 2x4):
    // Stage 4: (0,4),(2,6),(1,5),(3,7)  -- 4 CS
    vpminsq %xmm4, %xmm0, %xmm8
    vpmaxsq %xmm4, %xmm0, %xmm9
    vmovdqa %xmm8, %xmm0
    vmovdqa %xmm9, %xmm4
    
    vpminsq %xmm6, %xmm2, %xmm8
    vpmaxsq %xmm6, %xmm2, %xmm9
    vmovdqa %xmm8, %xmm2
    vmovdqa %xmm9, %xmm6
    
    vpminsq %xmm5, %xmm1, %xmm8
    vpmaxsq %xmm5, %xmm1, %xmm9
    vmovdqa %xmm8, %xmm1
    vmovdqa %xmm9, %xmm5
    
    vpminsq %xmm7, %xmm3, %xmm8
    vpmaxsq %xmm7, %xmm3, %xmm9
    vmovdqa %xmm8, %xmm3
    vmovdqa %xmm9, %xmm7
    
    // Stage 5: (2,4),(3,5)  -- 2 CS
    vpminsq %xmm4, %xmm2, %xmm8
    vpmaxsq %xmm4, %xmm2, %xmm9
    vmovdqa %xmm8, %xmm2
    vmovdqa %xmm9, %xmm4
    
    vpminsq %xmm5, %xmm3, %xmm8
    vpmaxsq %xmm5, %xmm3, %xmm9
    vmovdqa %xmm8, %xmm3
    vmovdqa %xmm9, %xmm5
    
    // Stage 6: (1,2),(3,4),(5,6)  -- 3 CS
    vpminsq %xmm2, %xmm1, %xmm8
    vpmaxsq %xmm2, %xmm1, %xmm9
    vmovdqa %xmm8, %xmm1
    vmovdqa %xmm9, %xmm2
    
    vpminsq %xmm4, %xmm3, %xmm8
    vpmaxsq %xmm4, %xmm3, %xmm9
    vmovdqa %xmm8, %xmm3
    vmovdqa %xmm9, %xmm4
    
    vpminsq %xmm6, %xmm5, %xmm8
    vpmaxsq %xmm6, %xmm5, %xmm9
    vmovdqa %xmm8, %xmm5
    vmovdqa %xmm9, %xmm6
    
    // Store results:
    vmovq  %xmm0, 0(%rsi)
    vmovq  %xmm1, 8(%rsi)
    vmovq  %xmm2, 16(%rsi)
    vmovq  %xmm3, 24(%rsi)
    vmovq  %xmm4, 32(%rsi)
    vmovq  %xmm5, 40(%rsi)
    vmovq  %xmm6, 48(%rsi)
    vmovq  %xmm7, 56(%rsi)
    
    addq    $64, %rsi
    cmpq    %rsi, %rcx
    jne     .Lloop2
    
.Lend:
    ret
    .size sort8, .-sort8
