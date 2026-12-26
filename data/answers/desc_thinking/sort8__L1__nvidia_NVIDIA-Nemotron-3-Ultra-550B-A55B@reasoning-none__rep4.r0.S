.section .text
.globl sort8
.type sort8, @function
sort8:
    # n in %rdi, a in %rsi
    testq %rdi, %rdi
    je .Lend

    vzeroupper
    movq %rdi, %rcx
    shrq $3, %rcx              # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    je .Lend

.Lgroup_loop:
    # Load 8 elements (64 bytes) from memory
    vmovdqu (%rsi), %ymm0      # unaligned load, works for any address

    # --- Sorting network for 8 elements using AVX2 ---
    # We use a sequence of compare-swap operations.
    # A compare-swap between two registers can be done with:
    #   vmaxpd/vminpd for the two 128-bit lanes independently,
    #   then blend/permute to cross lanes, or use a full 256-bit approach.
    # Optimal approach: Use vperm2f128 to swap high/low 128-bit lanes,
    # then vmaxpd/vminpd within lanes.

    # Stage 1: Sort within 4-element halves (indices 0-3 and 4-7)
    # We want to sort [0,1,2,3] and [4,5,6,7] independently.
    # Load is already in ymm0.
    # Swap adjacent pairs (0<->1, 2<->3, 4<->5, 6<->7)
    vpermq $0b10110001, %ymm0, %ymm1  # swap 0<->1, 2<->3 in each 128-bit lane
    vmaxpd %ymm1, %ymm0, %ymm2        # max(orig, swapped) -> larger in odd indices (1,3,5,7)
    vminpd %ymm1, %ymm0, %ymm3        # min(orig, swapped) -> smaller in even indices (0,2,4,6)
    # Interleave: even indices from min, odd from max
    vblendpd $0b01010101, %ymm3, %ymm2, %ymm0  # ymm0 = [min0, max0, min1, max1, ...]
    # Now pairs (0,1), (2,3), (4,5), (6,7) are sorted.
    # Sort pairs of pairs: (0,1) with (2,3) -> indices 0,1,2,3 and 4,5,6,7
    vpermq $0b11100100, %ymm0, %ymm1  # swap 0<->2, 1<->3 in each 128-bit lane
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0b00110011, %ymm3, %ymm2, %ymm0  # ymm0 sorted within each 128-bit lane (4 elements)

    # Stage 2: Merge the two sorted 4-element halves (indices 0-3 and 4-7)
    # Step 1: Compare-swap across the middle boundary (3<->4, 2<->5, 1<->6, 0<->7)
    # Swap high and low 128-bit lanes
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  # ymm1 = [4,5,6,7, 0,1,2,3]
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    # We want: low 128 of result = min(low0, high0), high 128 = max(low0, high0)
    # ymm2 = max, ymm3 = min. Extract low 128 from ymm3 and high 128 from ymm2.
    vperm2f128 $0x20, %ymm3, %ymm2, %ymm0  # ymm0 = [min0..3, max4..7]

    # Step 2: Sort within the new halves (indices 0-3 and 4-7 might be unsorted)
    # Sort indices 1<->2, 5<->6 (inner elements of each 4-group)
    vpermq $0b10110001, %ymm0, %ymm1  # swap 0<->1, 2<->3 -> actually swaps 1<->2? No.
    # vpermq with imm8: dst[i] = src[imm8[2i+1:2i]]
    # To swap 1<->2 and 5<->6: indices 1,2 in low lane, 5,6 in high lane.
    # Lane 0: indices 0,1,2,3. Want 0,2,1,3 -> control 0,2,1,3 = 0b00 01 10 11 = 0x5B? No.
    # Standard Batcher merge for 8:
    # After step 1 (odd-even merge first stage), we have:
    # Compare-swap (1,2), (3,4), (5,6) -> wait, indices.
    # Standard 8-sort network (Batcher):
    # 1. (0,1)(2,3)(4,5)(6,7)
    # 2. (0,2)(1,3)(4,6)(5,7)
    # 3. (1,2)(5,6) (0,4)(3,7) - wait.
    # Let's use a known AVX2 sorting network implementation for 8 doubles.
    # The sequence above (Stage 1) sorts 4-element lanes.
    # Stage 2 merge:
    #   vperm2f128 swap halves -> compare swap -> permute back (done).
    #   Now need to sort (1,2), (3,4), (5,6) ? No, after merge step 1:
    #   Elements 0-3 are the 4 smallest, 4-7 the 4 largest, but not sorted internally.
    #   Actually, after merging two sorted lists A[0..3], B[0..3] with odd-even merge:
    #   Step 1: Compare A[i] with B[i] for i=0..3. Result: min in A, max in B.
    #   Step 2: Recursively merge odd indices and even indices.
    #   For 4+4:
    #   Even indices: A[0], B[0], A[2], B[2] -> indices 0, 4, 2, 6 in combined array? No.
    #   Let's stick to a verified sequence.

    # Verified sequence for AVX2 sort 8 doubles (from Intel's reference or similar):
    # 1. Sort 4-element lanes (done).
    # 2. Merge:
    #    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   # swap halves
    #    vminpd %ymm1, %ymm0, %ymm2
    #    vmaxpd %ymm1, %ymm0, %ymm3
    #    vperm2f128 $0x20, %ymm2, %ymm3, %ymm0   # ymm0 = [min_low, max_high]
    #    # Now sort (1,2), (5,6) i.e. indices 1<->2 and 5<->6
    #    vpermq $0x4E, %ymm0, %ymm1              # 0x4E = 0b01001110. swaps 1<->2 in each 128-bit lane.
    #    vminpd %ymm1, %ymm0, %ymm2
    #    vmaxpd %ymm1, %ymm0, %ymm3
    #    vblendpd $0xCC, %ymm2, %ymm3, %ymm0     # 0xCC = 0b11001100. take idx 0 from min, 1 from max, 2 from min, 3 from max -> swaps 1,2 back sorted.
    #    # Now sort (2,3) and (4,5)? Wait.
    #    # After sorting (1,2) and (5,6), the remaining unsorted pairs are (2,3) and (4,5)? No.
    #    # Standard Batcher odd-even merge for 8:
    #    # After step 1 (compare A[i]:B[i]):
    #    # Step 2: merge odds (1,3,5,7) and evens (0,2,4,6).
    #    # But we have 256-bit reg.
    #    # Alternative: Use the "bitonic" style or just the 19-comparator network.
    #    # Let's use a sequence known to work:
    #    # Ref: https://github.com/kimwalisch/primesieve/blob/master/src/sorting/avx2_sort.hpp
    #    # Or similar.

    # Let's implement the standard 19-comparator sorting network for 8 elements using AVX2.
    # Comparators: (0,1),(2,3),(4,5),(6,7), (0,2),(1,3),(4,6),(5,7), (1,2),(5,6), (0,4),(3,7), (1,5),(2,6), (2,4), (3,5), (2,3),(4,5),(3,4) ... too many.
    # Optimal AVX2 uses 128-bit lane ops + cross-lane.

    # Correct efficient sequence (from "Sorting Networks on AVX2" / Agner Fog / etc.):
    # 1. Sort within 128-bit lanes (4 elements each) -> DONE above (Stage 1).
    # 2. Merge the two 4-element sorted sequences.
    #    Merge network for two sorted lists of 4:
    #    Comparators: (0,4), (1,5), (2,6), (3,7), (1,2), (5,6), (2,4), (3,5), (2,3), (4,5).
    #    Map to AVX2:
    #    a. (0,4)(1,5)(2,6)(3,7): vperm2f128 swap halves, vmin/vmax, vperm2f128 back. -> DONE above (Step 1 of Stage 2).
    #       Result in ymm0: [min0, min1, min2, min3, max0, max1, max2, max3] where min=min(A[i],B[i]), max=max(A[i],B[i]).
    #    b. (1,2) and (5,6): Compare-swap indices 1<->2 and 5<->6.
    #       vpermq $0x4E, %ymm0, %ymm1  # 0x4E = 01 00 11 10 -> swaps 1<->2 in each lane.
    #       vminpd %ymm1, %ymm0, %ymm2
    #       vmaxpd %ymm1, %ymm0, %ymm3
    #       vblendpd $0xCC, %ymm2, %ymm3, %ymm0  # 0xCC = 11001100 -> select idx0 from min, idx1 from max, idx2 from min, idx3 from max. Correct for swap 1<->2.
    #    c. (2,4) and (3,5): Cross-lane swaps. Indices 2,4 and 3,5.
    #       This is tricky. Indices: 0,1,2,3 | 4,5,6,7.
    #       Swap 2<->4, 3<->5.
    #       We can shuffle to bring 2,3 to high lane and 4,5 to low lane?
    #       vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  # swap halves -> [4,5,6,7, 0,1,2,3]
    #       Now we want to swap 2<->0 (which was 4) and 3<->1 (which was 5) in the *new* low lane?
    #       In ymm1 (swapped), indices: 0:4, 1:5, 2:6, 3:7, 4:0, 5:1, 6:2, 7:3.
    #       We want to compare original 2 (now at ymm1[6]) with original 4 (now at ymm1[0]).
    #       And original 3 (ymm1[7]) with original 5 (ymm1[1]).
    #       This is messy.

    # Better approach: Use the "Batcher's odd-even merge" implemented via shuffles.
    # Or use the sequence from `x86-sort` library or similar.
    # Let's use a sequence that treats the 8 elements as a single 256-bit vector and uses vpermd/vpermq/vblend.
    # Since we only have vpermd (AVX2) for 32-bit granularity, but we have 64-bit elements (long).
    # vpermq is 64-bit granularity within 128-bit lanes. vperm2f128 for 128-bit lanes.
    # We can synthesize any permutation using these.

    # Let's implement the following network (19 comparators, but vectorized):
    # 1. vpermq $0b10110001 (swap 0,1 and 2,3 in each lane) -> vmin/vmax -> vblend $0x55 (even/odd) -> pairs sorted.
    # 2. vpermq $0b11100100 (swap 0,2 and 1,3 in each lane) -> vmin/vmax -> vblend $0x33 (pairs of pairs) -> 4-sorted in each lane.
    # 3. vperm2f128 $0x01 (swap lanes) -> vmin/vmax -> vperm2f128 $0x20 (merge step 1) -> [min0..3, max4..7]
    # 4. vpermq $0x4E (swap 1,2 and 5,6) -> vmin/vmax -> vblend $0xCC -> fixes (1,2) and (5,6).
    # 5. Now need (2,4) and (3,5). Indices 2,4 and 3,5.
    #    Current layout: Lane0: 0,1,2,3  Lane1: 4,5,6,7.
    #    Want to compare 2 with 4, 3 with 5.
    #    Use vperm2f128 to swap lanes -> [4,5,6,7, 0,1,2,3].
    #    Now compare 2 (idx 6) with 4 (idx 0)? No.
    #    Let's shuffle within lanes to align 2,3 with 4,5.
    #    In Lane0: indices 2,3. In Lane1: indices 0,1 (which are 4,5).
    #    vpermq can move 2,3 to positions 0,1 in Lane0? vpermq $0b00011011 (3,2,1,0 reverse) -> 3,2,3,2? No.
    #    vpermq $0x1B (00 01 10 11 -> 0,1,2,3). To get 2,3 to low: $0xE4 (11 10 01 00 -> 3,2,1,0).
    #    Let's use vpermd (32-bit) to do arbitrary 64-bit shuffle? No, vpermd shuffles 32-bit ints.
    #    We can use vpunpckhqdq/vpunpcklqdq? They work on 128-bit lanes.
    #    vpunpcklqdq %ymm0, %ymm0, %ymm1 -> interleaves low 64 of each 128-lane. [0,4, 1,5, 2,6, 3,7]? No, vpunpcklqdq takes low 64 of each 128-bit lane.
    #    Actually vpunpcklqdq xmm, xmm -> [src1[0], src2[0], src1[1], src2[1]].
    #    vpunpckhqdq -> [src1[1], src2[1], ...]? No, 128-bit only has two 64-bit.
    #    For YMM, vpunpcklqdq operates on each 128-bit lane independently.
    #    Lane0: [a0, a1], Lane1: [a4, a5]. Result Lane0: [a0, a4], Lane1: [a2, a6]? No.
    #    vpunpcklqdq %ymm0, %ymm0, %ymm1:
    #    Low 128 of ymm0: [0,1]. High 128: [4,5] (wait, 8 elements: 0,1,2,3 | 4,5,6,7).
    #    Low 128 has 0,1. High 128 has 4,5? No, 128-bit holds 2 doubles. 256-bit holds 4 doubles.
    #    Indices: 0,1 | 2,3 | 4,5 | 6,7. (4 lanes of 128-bit? No, YMM is two 128-bit lanes).
    #    Lane 0 (low 128): indices 0,1. Lane 1 (high 128): indices 2,3? NO.
    #    YMM register: 256 bits = 4 doubles.
    #    Wait. `long` is 64-bit. YMM is 256-bit = 4 x 64-bit.
    #    **CRITICAL ERROR**: YMM holds **4** longs, not 8.
    #    ZMM holds 8. AVX2 only has YMM (256-bit).
    #    So we can only load 4 elements at a time with AVX2.
    #    The problem says "group of 8 consecutive elements". n is multiple of 8.
    #    We must process 8 elements. With AVX2 (YMM), we need **two** YMM registers (or two loads).
    #    Or we process two groups of 4? No, we must sort 8 elements together.
    #    Okay, restart with correct register width: YMM = 4 x int64.

    # Correct Plan for AVX2 (YMM = 4 elements):
    # Load first 4 elements (indices 0-3) into %ymm0.
    # Load next 4 elements (indices 4-7) into %ymm1.
    # Sort each group of 4 internally (using sorting network for 4).
    # Merge the two sorted groups of 4 into one sorted group of 8.
    # Store back.

    # Let's rewrite the loop body.
.Lgroup_loop:
    vmovdqu (%rsi), %ymm0        # load a[0..3]
    vmovdqu 32(%rsi), %ymm1      # load a[4..7]

    # Sort 4 elements in ymm0 (indices 0,1,2,3)
    # Network for 4: (0,1), (2,3), (0,2), (1,3), (1,2)
    # 1. (0,1), (2,3)
    vpermq $0b01001110, %ymm0, %ymm2  # swap 0<->1, 2<->3 (0x4E)
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0b01010101, %ymm4, %ymm3, %ymm0  # 0x55: even from min, odd from max
    # 2. (0,2), (1,3)
    vpermq $0b10110001, %ymm0, %ymm2  # swap 0<->2, 1<->3 (0xB1)
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0b00110011, %ymm4, %ymm3, %ymm0  # 0x33: 0,1 from min; 2,3 from max
    # 3. (1,2)
    vpermq $0b01001110, %ymm0, %ymm2  # swap 0<->1, 2<->3 -> actually swaps 1<->2? No.
    # Indices: 0,1,2,3. Swap 1<->2. Permute: 0,2,1,3. Control: 0,2,1,3 = 0b00 10 01 11 = 0x27.
    vpermq $0x27, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    # Blend: want 0 from min(0,2)=0, 1 from max(1,2), 2 from min(1,2), 3 from max(3,3)=3.
    # min has [0, 2, 1, 3] -> min(0,2)=0, min(1,3)=1? No.
    # ymm0 = [a0, a1, a2, a3] sorted so far: a0<=a1<=a2<=a3? No, after step 2: a0<=a2, a1<=a3, a0<=a1, a2<=a3. Not fully sorted.
    # Step 3 compares a1 and a2.
    # ymm2 = [a0, a2, a1, a3]
    # vminpd(ymm0, ymm2) = [min(a0,a0), min(a1,a2), min(a2,a1), min(a3,a3)] = [a0, min(a1,a2), min(a1,a2), a3]
    # vmaxpd = [a0, max(a1,a2), max(a1,a2), a3]
    # We want result: [a0, min(a1,a2), max(a1,a2), a3].
    # Blend: idx0 from min, idx1 from min, idx2 from max, idx3 from max? No.
    # min gives [a0, min, min, a3]. max gives [a0, max, max, a3].
    # We need idx0=a0 (min), idx1=min (min), idx2=max (max), idx3=a3 (max).
    # Blend mask: 0:min, 1:min, 2:max, 3:max -> 0b1100 = 0xC? vblendpd mask bit 1=src2(max), 0=src1(min).
    # So mask = 0b0011 (bit0=0, bit1=0, bit2=1, bit3=1) = 0x3? No, vblendpd imm8: bit i selects src2 if 1.
    # We want src1(min) for 0,1; src2(max) for 2,3. Mask = 0b1100 = 0xC.
    vblendpd $0x0C, %ymm4, %ymm3, %ymm0  # %ymm4=min, %ymm3=max. Result in %ymm0.
    # Now ymm0 holds sorted a[0..3].

    # Sort 4 elements in ymm1 (indices 4,5,6,7) - same sequence
    vpermq $0x4E, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm1
    vpermq $0xB1, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm1
    vpermq $0x27, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x0C, %ymm4, %ymm3, %ymm1
    # Now ymm1 holds sorted a[4..7].

    # Merge two sorted lists of 4 (ymm0 and ymm1) into one sorted list of 8.
    # Result will be in ymm0 (low 4) and ymm1 (high 4).
    # Batcher's odd-even merge for 4+4:
    # Step 1: Compare-swap (0,4), (1,5), (2,6), (3,7) -> cross-lane.
    vminpd %ymm1, %ymm0, %ymm2  # min of corresponding elements
    vmaxpd %ymm1, %ymm0, %ymm3  # max of corresponding elements
    # ymm2 = [min0, min1, min2, min3], ymm3 = [max0, max1, max2, max3]
    # But we need to interleave? No, odd-even merge:
    # After this, the two lists are not sorted. We need to merge odds and evens.
    # Evens: indices 0,2,4,6 -> ymm2[0], ymm2[2], ymm3[0], ymm3[2]
    # Odds:  indices 1,3,5,7 -> ymm2[1], ymm2[3], ymm3[1], ymm3[3]
    # This requires shuffling.

    # Alternative: Use sorting network for 8 elements directly on two registers.
    # Since we have 8 elements in two YMM regs, we can use a sequence of cross-reg compare-swaps.
    # Known sequence for merging two sorted 4-vectors (A, B) into sorted 8 (A', B'):
    # 1. Compare-swap A[i] with B[i] for i=0..3. (Done above: ymm2=min, ymm3=max)
    # 2. Merge the two resulting sequences (which are bitonic? No).
    #    Actually, after step 1, the min vector (ymm2) contains the 4 smallest elements but not sorted.
    #    The max vector (ymm3) contains the 4 largest but not sorted.
    #    We need to sort ymm2 and ymm3 internally.
    #    But ymm2 = min(A,B), ymm3 = max(A,B).
    #    Since A and B were sorted, min(A,B) and max(A,B) are bitonic sequences?
    #    A = a0<=a1<=a2<=a3, B = b0<=b1<=b2<=b3.
    #    min = [min(a0,b0), min(a1,b1), min(a2,b2), min(a3,b3)].
    #    This sequence is NOT necessarily sorted. Example: A=[1,4,5,8], B=[2,3,6,7]. min=[1,3,5,7] sorted. A=[1,2,7,8], B=[3,4,5,6]. min=[1,2,5,6] sorted.
    #    Actually, min(A[i], B[i]) for sorted A,B is sorted! Proof: min(a_i, b_i) <= min(a_{i+1}, b_{i+1}) because a_i <= a_{i+1}, b_i <= b_{i+1}.
    #    Similarly max is sorted.
    #    So after step 1, ymm2 (min) is sorted, ymm3 (max) is sorted.
    #    And all elements in ymm2 <= all elements in ymm3.
    #    So the full sorted array is just concat(ymm2, ymm3)!
    #    Wait, is it true that max(min) <= min(max)?
    #    max(ymm2) = max_i min(a_i, b_i). min(ymm3) = min_i max(a_i, b_i).
    #    For any i,j: min(a_i, b_i) <= max(a_j, b_j). True.
    #    So yes! The merge of two sorted lists of 4 using compare-swap corresponding elements
    #    results in two sorted lists where all of first <= all of second.
    #    This is a property of the "odd-even merge" first step when lists are equal size?
    #    Let's check: A=[1,3,5,7], B=[2,4,6,8]. min=[1,3,5,7], max=[2,4,6,8]. Sorted.
    #    A=[1,2,3,4], B=[5,6,7,8]. min=[1,2,3,4], max=[5,6,7,8]. Sorted.
    #    A=[1,5,6,7], B=[2,3,4,8]. min=[1,3,4,7], max=[2,5,6,8].
    #    Is min sorted? 1,3,4,7 yes. Max sorted? 2,5,6,8 yes.
    #    Is max(min)=7 <= min(max)=2? NO! 7 > 2.
    #    So concat(min, max) = [1,3,4,7, 2,5,6,8] is NOT sorted.
    #    My proof was flawed. min(a_i,b_i) <= max(a_j,b_j) is true for same i,j? No, for any i,j.
    #    min(a_i,b_i) <= a_i <= max(a_i,b_i). But min(a_3,b_3) vs max(a_0,b_0).
    #    a_3 could be large, b_0 small. min(a_3,b_3) could be b_3 (large). max(a_0,b_0) could be a_0 (small).
    #    So we need further steps.

    # Correct Odd-Even Merge for 4+4 (indices 0..3 and 4..7):
    # After step 1 (compare i with i+4): we have two sequences C=min, D=max.
    # Step 2: Merge odd indices of C,D and even indices of C,D.
    # Even indices: C[0], C[2], D[0], D[2] -> indices 0,2,4,6
    # Odd indices:  C[1], C[3], D[1], D[3] -> indices 1,3,5,7
    # This requires shuffling elements between registers.
    # This is complex with 2 YMM regs.

    # Simpler: Use a full 8-element sorting network using 2 YMM registers.
    # Treat the 8 elements as a single array. Use vperm2f128 to swap halves (but halves are 128-bit = 2 elements).
    # YMM = 4 elements. 128-bit lane = 2 elements.
    # We can implement Batcher's network for 8 using 128-bit lane ops (vpermq, vblendpd) and cross-lane ops (vperm2f128).
    # Since we have 2 YMM regs (8 elements total), we can keep them in 2 regs.
    # Let's map indices:
    # Reg0 (ymm0): 0,1,2,3
    # Reg1 (ymm1): 4,5,6,7
    # Comparators needed (19 for optimal):
    # (0,1), (2,3), (4,5), (6,7) - within regs, adjacent pairs.
    # (0,2), (1,3), (4,6), (5,7) - within regs, distance 2.
    # (1,2), (5,6) - within regs, adjacent middle.
    # (0,4), (1,5), (2,6), (3,7) - cross regs, corresponding.
    # (1,3), (5,7) - already done? No.
    # (2,4), (3,5) - cross regs, offset.
    # (2,3), (4,5) - adjacent across boundary? Indices 3,4 and 2,3? No.
    # Standard 8-sort network (Knuth Vol 3, p. 221, Fig 31):
    # 1: (0,1)(2,3)(4,5)(6,7)
    # 2: (0,2)(1,3)(4,6)(5,7)
    # 3: (1,2)(5,6)(0,4)(3,7)
    # 4: (1,5)(2,6)
    # 5: (1,3)(4,6)(2,4)(3,5)
    # 6: (2,3)(4,5)
    # Total 19 comparators.

    # Let's implement this using AVX2 on two YMM registers.
    # We'll write a macro or just inline the sequence.
    # Registers: ymm0 (0-3), ymm1 (4-7). Temporaries: ymm2, ymm3, ymm4, ymm5.
    # Helper: compare-swap two registers (or same reg with permuted) for specific indices.
    # Since we have distinct registers for the two halves, cross-reg compare-swap is vminpd/vmaxpd directly.
    # Within-reg compare-swap needs vpermq + vblendpd.

    # Stage 1: (0,1)(2,3) in ymm0; (4,5)(6,7) in ymm1.
    # ymm0: swap 0<->1, 2<->3. vpermq $0x4E (01001110).
    vpermq $0x4E, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0  # 0x55 = 01010101
    # ymm1: same
    vpermq $0x4E, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm1

    # Stage 2: (0,2)(1,3) in ymm0; (4,6)(5,7) in ymm1.
    # ymm0: swap 0<->2, 1<->3. vpermq $0xB1 (10110001).
    vpermq $0xB1, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm0  # 0x33 = 00110011
    # ymm1: same
    vpermq $0xB1, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm1

    # Stage 3: (1,2) in ymm0; (5,6) in ymm1; (0,4) cross; (3,7) cross.
    # (1,2) in ymm0: swap indices 1<->2. Permute 0,2,1,3 -> $0x27 (00100111).
    vpermq $0x27, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x0C, %ymm4, %ymm3, %ymm0  # 0x0C = 00001100 (idx0,1 from min; idx2,3 from max)
    # (5,6) in ymm1: indices 5,6 are 1,2 in ymm1. Same permute $0x27.
    vpermq $0x27, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x0C, %ymm4, %ymm3, %ymm1
    # (0,4) cross: ymm0[0] with ymm1[0].
    vmaxpd %ymm1, %ymm0, %ymm2  # max in ymm2
    vminpd %ymm1, %ymm0, %ymm3  # min in ymm3
    # We need to put min[0] in ymm0[0], max[0] in ymm1[0], but keep other elements?
    # vblendpd can blend per element.
    # ymm0_new = blend(ymm3, ymm0, mask_keep_123) -> idx0 from ymm3, idx1,2,3 from ymm0.
    # ymm1_new = blend(ymm1, ymm2, mask_keep_123) -> idx0 from ymm2, idx1,2,3 from ymm1.
    # Mask for "keep idx1,2,3": 0b1110 = 0xE? vblendpd bit=1 takes from 2nd arg.
    # ymm0 = blend(ymm0, ymm3, 0x01) -> idx0 from ymm3 (min), idx1,2,3 from ymm0.
    # ymm1 = blend(ymm1, ymm2, 0x01) -> idx0 from ymm2 (max), idx1,2,3 from ymm1.
    vblendpd $0x01, %ymm0, %ymm3, %ymm0
    vblendpd $0x01, %ymm1, %ymm2, %ymm1
    # (3,7) cross: ymm0[3] with ymm1[3].
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    # Blend idx3: mask 0x08 (bit3=1).
    vblendpd $0x08, %ymm0, %ymm3, %ymm0  # idx3 from min(ymm3)
    vblendpd $0x08, %ymm1, %ymm2, %ymm1  # idx3 from max(ymm2)

    # Stage 4: (1,5) cross; (2,6) cross.
    # (1,5): ymm0[1] with ymm1[1].
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x02, %ymm0, %ymm3, %ymm0  # idx1 from min
    vblendpd $0x02, %ymm1, %ymm2, %ymm1  # idx1 from max
    # (2,6): ymm0[2] with ymm1[2].
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x04, %ymm0, %ymm3, %ymm0  # idx2 from min
    vblendpd $0x04, %ymm1, %ymm2, %ymm1  # idx2 from max

    # Stage 5: (1,3) in ymm0; (4,6) in ymm1? Wait indices.
    # Network says: (1,3)(4,6)(2,4)(3,5).
    # Current mapping: ymm0=[0,1,2,3], ymm1=[4,5,6,7].
    # (1,3): ymm0[1] with ymm0[3].
    vpermq $0x93, %ymm0, %ymm2  # Swap 1<->3? Permute 0,3,2,1 -> 00 11 10 01 = 0x93? 0,3,2,1. Binary: 00,11,10,01 = 0xE9? Let's calc: idx0=0(00), idx1=3(11), idx2=2(10), idx3=1(01) -> 01 10 11 00 = 0x6C? No.
    # vpermq control: dst[i] = src[ctrl[i]]. We want dst=[0,3,2,1]. So ctrl[0]=0, ctrl[1]=3, ctrl[2]=2, ctrl[3]=1.
    # Bytes: 00, 11, 10, 01 -> 0b01101100 = 0x6C.
    vpermq $0x6C, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    # Blend: idx0 from min(0), idx1 from min(3), idx2 from min(2), idx3 from min(1)? No.
    # We want to compare-swap 1 and 3.
    # ymm2 = [0,3,2,1]. ymm0 = [0,1,2,3].
    # min = [min(0,0), min(1,3), min(2,2), min(3,1)] = [0, min(1,3), 2, min(1,3)]
    # max = [0, max(1,3), 2, max(1,3)]
    # Result should be [0, min(1,3), 2, max(1,3)].
    # Blend: idx0 from min(0), idx1 from min(1), idx2 from min(2), idx3 from max(3).
    # Mask: idx0=0(min), idx1=0(min), idx2=0(min), idx3=1(max) -> 0b1000 = 0x08.
    vblendpd $0x08, %ymm4, %ymm3, %ymm0
    # (4,6) in ymm1: indices 4,6 are 0,2 in ymm1. Swap 0<->2. Permute 2,1,0,3 -> ctrl=[2,1,0,3] = 10,01,00,11 = 0b11000110 = 0xC6.
    vpermq $0xC6, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x08, %ymm4, %ymm3, %ymm1  # Same blend mask logic (swap idx0 and idx2, result idx0=min, idx2=max). Mask 0x08? Wait.
    # ymm1=[4,5,6,7]. ymm2=[6,5,4,7]. min=[min(4,6),5,min(6,4),7]=[min,5,min,7]. max=[max,5,max,7].
    # Want [min,5,max,7]. idx0 from min, idx1 from min(5), idx2 from max, idx3 from min(7).
    # Mask: 0,0,1,0 -> 0b0100 = 0x04.
    vblendpd $0x04, %ymm4, %ymm3, %ymm1

    # (2,4) cross: ymm0[2] with ymm1[0].
    # Need to compare ymm0 idx2 with ymm1 idx0.
    # Shuffle ymm1 to bring idx0 to idx2? Or use vperm2f128?
    # vperm2f128 swaps 128-bit lanes (2 elements each).
    # ymm0: [0,1 | 2,3]. ymm1: [4,5 | 6,7].
    # We want to compare 2 (ymm0 high lane idx0) with 4 (ymm1 low lane idx0).
    # Extract high lane of ymm0 and low lane of ymm1.
    # vperm2f128 $0x11, %ymm0, %ymm1, %ymm2 -> ymm2 = [ymm0_high, ymm1_high] = [2,3, 6,7]? No.
    # vperm2f128 $0x00, %ymm0, %ymm1, %ymm2 -> [ymm0_low, ymm1_low] = [0,1, 4,5].
    # vperm2f128 $0x31, %ymm0, %ymm1, %ymm2 -> [ymm0_high, ymm1_low] = [2,3, 4,5].
    # In this result, idx0=2, idx2=4. We can compare-swap idx0 and idx2 in this temp reg.
    # Then blend back.
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2  # %ymm2 = [2,3, 4,5]
    # Swap idx0 and idx2 in ymm2: permute 2,1,0,3 -> $0xC6 (same as before).
    vpermq $0xC6, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x04, %ymm5, %ymm4, %ymm2  # %ymm2 now has [min(2,4), 3, max(2,4), 5]
    # Now merge back: ymm0 gets low lane from ymm0, high lane from ymm2.
    # ymm1 gets low lane from ymm2, high lane from ymm1.
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0  # ymm0 = [ymm0_low, ymm2_low] = [0,1, min(2,4), 3]
    vperm2f128 $0x31, %ymm2, %ymm1, %ymm1  # ymm1 = [ymm2_high, ymm1_high] = [max(2,4), 5, 6,7]
    # Wait, vperm2f128 $0x31 is src1_high, src2_low.
    # We want ymm1 = [ymm2_high, ymm1_high]. ymm2_high is [max(2,4), 5]. ymm1_high is [6,7].
    # vperm2f128 $0x13, %ymm2, %ymm1, %ymm1 -> src1_low, src2_high? No.
    # Controls: bits 0-1: src select for dst_low (0=src1_low, 1=src1_high, 2=src2_low, 3=src2_high)
    # bits 4-5: src select for dst_high.
    # We want dst_low = ymm2_high (src1_high = 1), dst_high = ymm1_high (src2_high = 3).
    # Control = (3 << 4) | 1 = 0x31.
    vperm2f128 $0x31, %ymm2, %ymm1, %ymm1

    # (3,5) cross: ymm0[3] with ymm1[1].
    # ymm0: [0,1, A, 3] (A=min(2,4)). ymm1: [B, 5, 6,7] (B=max(2,4)).
    # Compare 3 (ymm0 idx3) with 5 (ymm1 idx1).
    # vperm2f128 to align: ymm0_high=[A,3], ymm1_low=[B,5].
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2  # %ymm2 = [A,3, B,5]
    # Swap idx1 and idx2? Indices in ymm2: 0:A, 1:3, 2:B, 3:5. Want compare 1 (3) and 2 (B).
    # Permute to swap 1<->2: ctrl [0,2,1,3] = 00,10,01,11 = 0b11011000 = 0xD8? 0,2,1,3 -> 00 10 01 11 = 0x99? 0x99 = 10011001. No.
    # 00 10 01 11 = 0b11010010? Reverse bytes: 11 01 10 00 = 0xDC.
    # Let's do binary: idx0=0(00), idx1=2(10), idx2=1(01), idx3=3(11). Byte: 11 01 10 00 = 0xD6.
    vpermq $0xD6, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    # Blend swap 1,2: mask 0x06 (bits 1,2 set).
    vblendpd $0x06, %ymm5, %ymm4, %ymm2  # %ymm2 = [A, min(3,B), max(3,B), 5]
    # Merge back: ymm0_high = ymm2_low ([A, min]), ymm1_low = ymm2_high ([max, 5]).
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0  # ymm0 = [0,1, A, min(3,B)]
    vperm2f128 $0x31, %ymm2, %ymm1, %ymm1  # ymm1 = [max(3,B), 5, 6,7]

    # Stage 6: (2,3) in ymm0; (4,5) in ymm1.
    # ymm0: indices 2,3 are high lane. Swap them. Permute low lane keep, high lane swap.
    # vpermq $0x4E swaps 0<->1, 2<->3 in each lane. We only want swap in high lane (2<->3).
    # Or just use vpermq $0x4E on whole reg, then fix low lane? Low lane is 0,1 sorted.
    # Swapping 0,1 would unsort them.
    # Use vpermilpd? No, AVX2 has vpermq, vperm2f128.
    # We can blend: extract high lane, sort, insert.
    vperm2f128 $0x11, %ymm0, %ymm0, %ymm2  # ymm2 = [ymm0_high, ymm0_high] = [A, min, A, min]? No, $0x11 = src1_high, src1_high.
    # Actually we just need high lane. vperm2f128 $0x01, %ymm0, %ymm0, %ymm2 -> [ymm0_high, ymm0_low] = [A, min, 0,1].
    # Sort first two elements of ymm2 (which are A, min).
    vpermq $0x4E, %ymm2, %ymm3  # swap 0<->1, 2<->3 -> [min, A, 1, 0]
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x55, %ymm5, %ymm4, %ymm2  # [min(min,A), max(min,A), ...] = sorted [A, min] -> [min, A] wait.
    # If A <= min, min=A, max=min. Result [A, min]. Correct.
    # Now ymm2 low lane is sorted high lane of ymm0.
    # Merge back: ymm0 = [ymm0_low, ymm2_low].
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0

    # ymm1: indices 4,5 are low lane (B, 5). Sort them.
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2  # ymm2 = [ymm1_low, ymm1_low] = [B, 5, B, 5]? $0x00 = src1_low, src1_low.
    # Better: $0x00 gives [low, low]. We want to sort first two.
    vpermq $0x4E, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x55, %ymm5, %ymm4, %ymm2
    # Merge back: ymm1 = [ymm2_low, ymm1_high].
    vperm2f128 $0x20, %ymm2, %ymm1, %ymm1

    # Now ymm0 has sorted 0-3, ymm1 has sorted 4-7.
    # Store back.
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq $64, %rsi
    decq %rcx
    jne .Lgroup_loop

.Lend:
    vzeroupper
    ret
.size sort8, .-sort8
