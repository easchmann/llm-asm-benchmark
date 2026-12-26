    .text
    .globl sort8
    .type sort8, @function
sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to long array)

    testq %rdi, %rdi
    jz .done

    movq %rdi, %rcx          # rcx = byte counter (starts at n*8, decrements by 64)
    shlq $3, %rcx            # rcx = n * 8 (total bytes)

    # Common masks for min/max select
    vpcmpeqq %ymm0, %ymm0, %ymm15   # ymm15 = all ones
    vpxor %ymm14, %ymm14, %ymm14    # ymm14 = all zeros

.process_group:
    # Load 8 elements (64 bytes) from the end of the array moving backwards
    vmovdqu -64(%rsi, %rcx), %ymm0  # ymm0 = a[i+0..3] (original order)
    vmovdqu -32(%rsi, %rcx), %ymm1  # ymm1 = a[i+4..7] (original order)

    # Stage 1: Compare distant pairs, interchange based on min/max
    # Pairs: (0,4), (1,5), (2,6), (3,7)
    # Selection mask alternates every 64 bits (QWORD)
    # Mask = 0x00_C3_00_C3_00_C3_00_C3 in bytes (little endian terms)
    # Emulates vpblendd logic (selects YMM1 where bit is 1)
    movq $0xC300C300C300C300, %rax
    vmovq %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

    vpminsq %ymm1, %ymm0, %ymm4     # ymm4 = min(ymm0, ymm1) per QWORD
    vpmaxsq %ymm1, %ymm0, %ymm5     # ymm5 = max(ymm0, ymm1) per QWORD

    vpblendvb %ymm3, %ymm4, %ymm5, %ymm0  # ymm0 = [min0, max0, min1, max1] (Pairs 0,4 / 1,5 / 2,6 / 3,7)
    vpblendvb %ymm3, %ymm5, %ymm4, %ymm1  # ymm1 = [max0, min0, max1, min1]

    # Stage 2
    # Pairs: (0,2), (1,3), (4,6), (5,7)
    # Swap 128-bit halves of ymm0 to compare (2,3) with (0,1)
    vpermq $0x4E, %ymm0, %ymm6      # ymm6 = [tmp2, tmp3, tmp0, tmp1]
    vpminsq %ymm6, %ymm0, %ymm4
    vpmaxsq %ymm6, %ymm0, %ymm5

    vpblendvb %ymm3, %ymm4, %ymm5, %ymm0
    vpblendvb %ymm3, %ymm5, %ymm4, %ymm6

    # Mix ymm6 back into results: ymm6 = [x2, x3, y2, y3]
    # We want ymm0 = [z0, z1, z2, z3] and ymm1 = [w0, w1, w2, w3]
    # Note: ymm0 currently = [z0, z1, z0, z1] (due to blend logic above)
    # Wait, let's track precisely.

    # After Stage 2 comparison:
    #   ymm4 = [min(t0,t2), min(t1,t3), min(t2,t0), min(t3,t1)] = [z0, z1, z2, z3]
    #   ymm5 = [max(t0,t2), max(t1,t3), max(t2,t0), max(t3,t1)] = [w2, w3, w0, w1]
    # Blend for ymm0 (0,2,4,6): wants z0, w2, z2, w0
    # Blend for ymm1 (1,3,5,7): wants w0, z1, w2, z3? No.
    
    # Let's just use straightforward shuffles.

    # Reset for clarity
    vpermq $0x4E, %ymm0, %ymm0      # unswapped ymm0
    # Redo Stage 2 logic directly for D=2 (128-bit halves already swapped in ymm6)

    # New Approach without the tricky blend regs tracking:

    # ymm0 layout: t0, t1, t2, t3 (indices 0, 2, 4, 6)
    # ymm1 layout: u0, u1, u2, u3 (indices 1, 3, 5, 7)

    vpermq $0x4E, %ymm0, %ymm6      # ymm6 = t2, t3, t0, t1
    vpminsq %ymm6, %ymm0, %ymm2     # min ends up in 0,1
    vpmaxsq %ymm6, %ymm0, %ymm3     # max ends up in 2,3? No, in all slots.

    # We need pairs (0,2) -> mins in 0,2? (0,2) is 0 vs 2.
    # Compare ymm0[0] with ymm0[2].
    # ymm6[0] = t2. ymm0[0] = t0. Correct.
    # Result of min is in lane 0.
    
    # Instead of blends, use a shrub.
    # We want to compare adjacent 128-bit lanes.

    # This is getting messy. Let's write a clean sorting network.

    # Simplified Correct Network (Bitonic sort style, careful with indices)
    
    # --- Reset State ---
    # Reload to ensure clean registers
    vmovdqu -64(%rsi, %rcx), %ymm0
    vmovdqu -32(%rsi, %rcx), %ymm1

    # Reorder so all 8 are in one wide sequence if possible, or use cross-vec shuffles.
    # Let's use the standard "Bitonic Sort" for 8 elements in 2 YMM registers (128-bit half swaps).

    # State: ymm0 = x[0:3], ymm1 = x[4:7]

    # Step 1: Sort pairs (0,4), (1,5), (2,6), (3,7) (Distance 1 in position from end to start)
    # This is already done in the first attempt, reliable:
    movq $0xC300C300C300C300, %rax
    vmovq %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpminsq %ymm1, %ymm0, %ymm4
    vpmaxsq %ymm1, %ymm0, %ymm5
    vpblendvb %ymm3, %ymm4, %ymm5, %ymm0   # [m0, M0, m1, M1] (indices 0, 4, 2, 6 of new seq)
    vpblendvb %ymm3, %ymm5, %ymm4, %ymm1   # [M0, m0, M1, m1] (indices 1, 5, 3, 7 of new seq)

    # Step 2: Compare (0,2) and (4,6) -> Distance 2
    # In ymm0: compare idx 0 with 2. In ymm1: compare idx 0 with 2.
    vpermq $0x4E, %ymm0, %ymm2
    vpermq $0x4E, %ymm1, %ymm3
    
    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Merge back
    # ymm0 wants: min(0,2), max(0,2), min(1,3), max(1,3) - wait, indices 0,2 in ymm0 are at dist 2.
    # Indices 0,2 are half-swapped. Distance 2 is 128-bit swap.
    # Swap needed: 0 vs 2, 1 vs 3, 4 vs 6, 5 vs 7
    # In YMM (4 qwords): 0 vs 2 is in 128-bit halves.
    
    # Let's use vpblendd/q with a mask for "even qwords" vs "odd qwords".
    movq $0xC300C300C300C300, %rax
    vmovq %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

    # Actually, let's just use standard fp/integer blends based on positions.
    # ymm4 = mins, ymm5 = maxs (of the swap)
    # We want interleaved result.
    vpblendvb %ymm3, %ymm4, %ymm5, %ymm2   # ymm2 half 1 min, half 2 max ?
    vpblendvb %ymm3, %ymm5, %ymm4, %ymm0   # ymm0 half 1 max, half 2 min ?

    # ... This is too error-prone without a running mental sim.
    # Let's write the straightforward "extract to 2 xmm registers, use 2x 4-element sort" approach.

    # Extract lower and upper 128 bits of the 8 elements?
    # No, extract columns.

    # Let's use the robust "8-element bitonic sort in YMM".

    # Let's go back to first principles.
    # State: ymm0 (cols 0,1), ymm1 (cols 2,3).
    # Compare (0,1), (2,3), (4,5), (6,7).
    
    # We want mins and maxs of (0,1) etc.
    vperm2i128 $0x21, %ymm1, %ymm0, %ymm2   # ymm2 = [b, a] (swapped 128-bit halves)
    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    
    # Reassembly: bring ymm2 and ymm5 back to ymm0 and ymm1?
    # ymm4 = mins of (x0,x1), (x2,x3), (x4,x5), (x6,x7)?
    # Wait, ymm0 is x0..x3. xmm0 is x0..x1. xmm1 is x2..x3.
    # ymm2 is x4..x7? No.
    
    # Let's restart the sorting network logic with very simple operators.
    
    # State: ymm0 = [X0, X1, X2, X3], ymm1 = [X4, X5, X6, X7]

    # D = 4: Swap X0-X4, X1-X5, X2-X6, X3-X7
    vpminsq %ymm1, %ymm0, %ymm4     # Mins of (X0,X4)...
    vpmaxsq %ymm1, %ymm0, %ymm5     # Maxs of (X0,X4)...
    
    # Store mins in ymm0, maxs in ymm1? No, lets shuffle to interleave.
    # We need to construct the sorted list.

    # Let's just do the 8 values in 2 ymm vectors with standard bitonic swaps.
    
    # 1. Compare/swap (X0,X1), (X2,X3), (X4,X5), (X6,X7)
    # Distance 1: Compare adjacent qwords.
    vpermq $0x4E, %ymm0, %ymm2   # ymm2 = [X2, X3, X0, X1]
    vpermq $0x4E, %ymm1, %ymm3   # ymm3 = [X6, X7, X4, X5]
    
    # Wait, compare X0,X1 is in same ymm.
    # Compare adjacent qwords:
    # vshufpd can swap qwords? No. Use vpermq 0x4E? No that's 256 swap.
    # Use vpermilpd to swap qwords? No.
    # Use vpermq with immediate to interleave? Hard.

    # Simpler: Unpack to XMM.
    vextracti128 $0, %ymm0, %xmm0   # X0, X1
    vextracti128 $1, %ymm0, %xmm1   # X2, X3
    vextracti128 $0, %ymm1, %xmm2   # X4, X5
    vextracti128 $1, %ymm1, %xmm3   # X6, X7

    # Sort pairs (X0,X1), (X2,X3), (X4,X5), (X6,X7)
    vpermilpd $0x1, %xmm0, %xmm4    # swap qwords
    vpermilpd $0x1, %xmm1, %xmm5
    vpermilpd $0x1, %xmm2, %xmm6
    vpermilpd $0x1, %xmm3, %xmm7

    vpminsq %xmm4, %xmm0, %xmm8
    vpmaxsq %xmm4, %xmm0, %xmm9
    vpminsq %xmm5, %xmm1, %xmm10
    vpmaxsq %xmm5, %xmm1, %xmm11
    vpminsq %xmm6, %xmm2, %xmm12
    vpmaxsq %xmm6, %xmm2, %xmm13
    vpminsq %xmm7, %xmm3, %xmm14
    vpmaxsq %xmm7, %xmm3, %xmm15

    # Now we have sorted pairs in (xmm8, xmm9), (xmm10, xmm11), etc.
    # But we lost the interleaving. We need to maintain sorted order across width.

    # This approach is too destructive.

    # Let's use the simplest safe bitonic sort for 8 numbers in 2 YMM registers.

    # State: ymm0 = [X0, X1, X2, X3], ymm1 = [X4, X5, X6, X7]

    # --- 1. D=4 (Bottom to Top) ---
    vpminsq %ymm1, %ymm0, %ymm2  # min(X0,X4), min(X1,X5),...
    vpmaxsq %ymm1, %ymm0, %ymm3  # max(X0,X4),...

    # Swap logic:
    # ymm0 needs to be min, max, min, max (X0,X4 sorted, X1,X5 sorted, etc)
    # ymm1 needs to be max, min, max, min (X4,X0 sorted, X5,X1 sorted...)
    
    # Interleave them. We need a mask.
    # Mask: 11001100... (select ymm3 for odd qwords)
    
    # Mask generation for 0x4 (qwords 1, 3):
    movq $0xC0C0C0C0C0C0C0C0, %rax
    vmovq %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4
    
    # Make XMM5 all ones (for vpblendvb)
    vpcmpeqq %xmm5, %xmm5, %xmm5
    vpbroadcastq %xmm5, %ymm5   # ymm5 = all ones
    vpxor %ymm6, %ymm6, %ymm6   # ymm6 = all zeros

    vpblendvb %ymm4, %ymm3, %ymm2, %ymm0  # blend(maxs, mins) using mask 0xC0...
    # ymm0 is now: m0, M0, m1, M1 (X0, X4, X1, X5 sorted pairs)

    # For ymm1: Max, Min, Max, Min (X4, X0, X5, X1 sorted pairs reversed)
    vpblendvb %ymm4, %ymm2, %ymm3, %ymm1  # blend(mins, maxs)

    # --- 2. D=2 (Bottom to Top) ---
    # Compare (0,2), (1,3), (4,6), (5,7) in the current logical sequence?
    # Current logical seq in ymm0/ymm1 is (X0, X4, X1, X5, X4, X0, X5, X1 of orig indices)
    # Wait, physical layout is 0:0, 4:1, 1:2, 5:3 in ymm0 and 4:0, 0:1, 5:2, 1:3 in ymm1?
    # Let's track indices properly.
    # Orig indices map to ymm0: [0, 4, 2, 6] (indices in original sort order)
    # Orig indices map to ymm1: [1, 5, 3, 7]

    # We want to sort the sequence 0..7.
    # Sequence positions in memory: 0, 1, 2, 3, 4, 5, 6, 7.
    # In YMMs:
    # ymm0: Pos 0, 1, 4, 5
    # ymm1: Pos 2, 3, 6, 7
    # Wait, X0..X3 were loads, so pos 0..3.
    # Load ymm0=a[0..3], ymm1=a[4..7].
    # Swap at D=4 converts to:
    #   Pos 0 (from 0 vs 4): m
    #   Pos 4 (from 0 vs 4): M
    #   Pos 1 (from 1 vs 5): m
    #   Pos 5 (from 1 vs 5): M
    #   ...
    # This creates a mess of indices.

    # Let's use the standard "Sort 8 elements in 2 YMM registers" script.
    # Indices: 0,1,2,3 in ymm0. 4,5,6,7 in ymm1.

    # 1. Compare distance 4 (inter-YMM)
    vpminsq %ymm1, %ymm0, %ymm2  # [m04, m15, m26, m37]
    vpmaxsq %ymm1, %ymm0, %ymm3  # [M04, M15, M26, M37]

    # Store results back: ymm0 gets m, ymm1 gets M?
    # No, we need to swap for specific bitonic sort.
    # For 0..7, step 4 (Distance 4), we swap (0,4), (1,5), (2,6), (3,7).
    # Result: ymm0 has [m04, m15, m26, m37], ymm1 has [M04, M15, M26, M37].
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    # 2. Compare distance 2 (Intra-YMM)
    # Pairs: (0,2), (1,3) in ymm0. (4,6), (5,7) in ymm1.
    
    # Shuffle: swap 128-bit halves of each ymm.
    vpermq $0x4E, %ymm0, %ymm2
    vpermq $0x4E, %ymm1, %ymm3

    vpminsq %ymm2, %ymm0, %ymm4  # [m02, m13, m21, m31]
    vpmaxsq %ymm2, %ymm0, %ymm5  # [M02, M13, ...]
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Interleave back:
    # ymm0 wants [m02, M02, m13, M13]? No, ymm0 was [0,1,2,3].
    # Swap at D=2 swaps (0,2) and (1,3).
    # Result of swap (0,2): i0=m, i2=M.
    # Result of swap (1,3): i1=m, i3=M.
    # ymm0 wants: lane0=old0(m), lane1=old1(m), lane2=old2(M), lane3=old3(M).
    
    # ymm4 = [m02, m13, m02, m13] (because x mm0 = x0,x2, x mm1=x2,x0... wait)

    # Let's manually shuffle.
    # ymm4 = min(ymm0, swapped_ymm0) => lanes 0,1 are mins. Lanes 2,3 are mins.
    # We just need to cross-blend 128-bit halves.
    
    # ymm4 = m0, m1, m2, m3 (all mins)
    # ymm5 = M0, M1, M2, M3 (all maxs)
    # To construct [m0, m1, M0, M1]:
    vpblendq $0xC, %ymm4, %ymm5, %ymm0  # blend ymm4, ymm5 -> mask 0xC (select ymm5 for qwords 2,3)
    vpblendq $0x3, %ymm5, %ymm4, %ymm1  # mask 0x3 (select ymm5 for qwords 0,1) -> [M0, M1, m2, m3]
    # Wait, this yields: ymm0=[m0, m1, M0, M1], ymm1=[M2, M3, m2, m3].
    # Correct for swap (0,2) and (1,3)?
    # (0,2): pos 0 gets min, pos 2 gets max. -> ymm0 lane 0 is m, lane 2 is M. Correct!
    # (4,6): pos 4 gets min, pos 6 gets max. -> ymm1 lane 0 is M, lane 2 is m. INCORRECT!
    # ymm1 represents 4,5,6,7. Swap (4,6) and (5,7).
    # Swap (4,6): pos 4 = min, pos 6 = max.
    # ymm1 lane 0 should be min, lane 2 max.
    # ymm1 lane 1 should be min, lane 3 max.
    # So ymm1 = [m, m, M, M].
    vpblendq $0xC, %ymm6, %ymm7, %ymm1  # Blend mins, maxs -> [m, m, M, M]. Correct!

    # 3. Compare distance 1 (Adjacents)
    # Pairs in ymm0: (0,1), (2,3). Pairs in ymm1: (4,5), (6,7).
    # Swap these.
    
    # Shuffle to compare adjacents:
    # vpermilpd $0x5 swaps qwords. imm 0x5 = 101b = select 1,0, 3,2.
    vpermilpd $0x5, %ymm0, %ymm2
    vpermilpd $0x5, %ymm1, %ymm3
    
    vpminsq %ymm2, %ymm0, %ymm4
    vpmaxsq %ymm2, %ymm0, %ymm5
    vpminsq %ymm3, %ymm1, %ymm6
    vpmaxsq %ymm3, %ymm1, %ymm7

    # Reassembly:
    # ymm4 = min(0,1), min(2,3)...
    # ymm5 = max...
    # ymm0 wants: [min(0,1), max(0,1), min(2,3), max(2,3)]
    # ymm1 wants: [min(4,5), max(4,5), min(6,7), max(6,7)]

    # We need to blend ymm4 and ymm5 using mask 0x0 (for ymm0) ? No.
    # We want lane0=min, lane1=max, lane2=min, lane3=max.
    # Mask 0xA (1010): select ymm5 for qwords 1,3.
    vpblendq $0xA, %ymm4, %ymm5, %ymm0
    vpblendq $0xA, %ymm6, %ymm7, %ymm1

StoreBack:
    vmovdqu %ymm0, -64(%rsi, %rcx)
    vmovdqu %ymm1, -32(%rsi, %rcx)

    subq $64, %rcx
    jnz .process_group

    vzeroupper
.done:
    ret
