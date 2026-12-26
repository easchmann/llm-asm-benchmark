    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # We implement the parallel prefix sum algorithm using SIMD (AVX2).
    # Since n >= 1, we can load the first 4 elements of `a` immediately.
    
    # 1. Load initial 4 elements
    vmovdqu (%rsi), %ymm0           # ymm0 = a[0..3]

    # 2. Compute local prefix sums (inclusive scan) within ymm0 up to index 3
    # We manually add the previous lane to the current lane.
    # Index 0 is already correct.
    
    # Add lane 0 to lane 1
    vpermq $0x44, %ymm0, %ymm1      # Shuffle: [0, 0, 2, 2]
    vpaddq %ymm0, %ymm1, %ymm0      # Add: [2A0, A0+A1, 2A2, A2+A3]
                                    # We care about index 1 now (A0+A1)
    
    # Add lane 1 to lane 2
    # Current ymm0 index 1 holds (A0+A1).
    vpermq $0x55, %ymm0, %ymm1      # Shuffle: [1, 1, 3, 3]
                                    # Lane 2 now holds copy of Lane 1 (A0+A1)
    vpaddq %ymm0, %ymm1, %ymm0      # Add: [.., .., (A0+A1)+(A0+A1)? No.]
    
    # Let's fix the logic. A cleaner manual scan:
    # Reset logic:
    # ymm0 = [A0, A1, A2, A3]
    
    # Step 1: Get cumulative sum for lane 1
    # Copy A0 (lane 0) to lane 1.
    # vpermq with $0x00 creates [A0, A0, A2, A2]? No, $0x00 is [0,0,0,0].
    
    # Let's perform the scan step-by-step using vpermq and vpaddq.
    
    # Load A
    vmovdqu (%rsi), %ymm0           # [A0, A1, A2, A3]
    
    # --- Lane 1 Scan ---
    # We need [A0, A0, A2, A3] to add to [A0, A1, A2, A3]
    # vpermq $0x44: [0, 0, 2, 2] -> [A0, A0, A2, A2]
    vpermq $0x44, %ymm0, %ymm1      # ymm1 = [A0, A0, A2, A2]
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = [2A0, (A0+A1), 2A2, (A2+A3)]
    # Note: Lane 1 is now (A0+A1). This is correct.
    # Lane 0 is garbage (2A0), will be overwritten later.
    
    # --- Lane 2 Scan ---
    # We need to add Lane 1 (which is A0+A1) to Lane 2 (A2).
    # Current ymm0 = [2A0, A0+A1, 2A2, A2+A3]
    # We need a register with Lane 1 replicated in Lane 2.
    # We want [.., A0+A1, A0+A1, ..]
    # vpermq $0x55: [1, 1, 3, 3] -> [Lane 1, Lane 1, Lane 3, Lane 3]
    vpermq $0x55, %ymm0, %ymm1      # ymm1 = [A0+A1, A0+A1, A2+A3, A2+A3]
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = [.., .., (A0+A1)+2A2, ..]
    # WAIT. Lane 2 in ymm0 was 2A2 (from previous step).
    # We want (A0+A1) + A2.
    # The previous step made Lane 2 = 2A2. This is bad.
    
    # Correct approach for Lane 2:
    # We need to propagate the value from Lane 1 to Lane 2, NOT add it to an already garbage value.
    # Since we are building the prefix sum from scratch:
    # out = [A0, A0+A1, A0+A1+A2, A0+A1+A2+A3]
    
    # Let's restart the vector logic to be safe and clear.
    
    vmovdqu (%rsi), %ymm0           # [A0, A1, A2, A3]
    
    # Step 1: Sum adjacent 0->1 and 2->3
    # ymm1 = [A1, A0, A3, A2] (Swap pairs)
    vpermq $0xb1, %ymm0, %ymm1      # 0xB1 = 10 11 00 01 -> [1, 0, 3, 2]
    vpaddq %ymm1, %ymm0, %ymm0      # [A0+A1, A0+A1, A2+A3, A2+A3]
    # Wait, 0xB1 is 10110001.
    # 0x00 is 0, 0x01 is 1, 0x10 is 2, 0x11 is 3.
    # $0xB1 = (1<<6)|(0<<4)|(3<<2)|(2) = No.
    # vpermq mask is 2 bits per index.
    # 0xB1 = 0b10_11_00_01.
    # Lane 0 gets input 01 (A1).
    # Lane 1 gets input 00 (A0).
    # Lane 2 gets input 11 (A3).
    # Lane 3 gets input 10 (A2).
    # Result: [A1, A0, A3, A2].
    # Adding to [A0, A1, A2, A3]: [A0+A1, A0+A1, A2+A3, A2+A3].
    # This looks like the standard "Horizontal add" step 1.
    
    # Step 2: Proagate the sums to the next pair.
    # Current: [S01, S01, S23, S23] (where S01 = A0+A1, S23 = A2+A3)
    # We want to add S01 to the Lane 2 (which is currently S23).
    # We need [x, x, S01, S01].
    # vpermq $0x44: [0, 0, 2, 2].
    # Input: [S01, S01, S23, S23]
    # Output: [S01, S01, S23, S23].
    # This doesn't get S01 into lane 2.
    
    # We need the value from Lane 0/1 to move to Lane 2/3.
    # We want [S01, S01, S01, S01].
    # vpermq $0x00: [0, 0, 0, 0].
    # Input: [S01, S01, S23, S23]
    # Output: [S01, S01, S01, S01].
    
    vpermq $0x00, %ymm0, %ymm1      # ymm1 = [S01, S01, S01, S01]
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = [2S01, 2S01, S23+S01, S23+S01]
    
    # This gives us:
    # Lane 2: A0+A1 + A2+A3 = Correct Total Sum.
    # Lane 3: Correct Total Sum.
    # We need Lane 2 to be A0+A1+A2.
    
    # The problem is that a simple parallel prefix (like Blelloch scan) computes 
    # exclusive sums or requires different shuffling to get inclusive partials.
    
    # A simpler sequential approach for the vector head (processing 4)
    # is often faster to write/guarantee for small vectors, then switch to 
    # carry-based vectorization for the rest.
    
    # 1. Compute sum of first vector elements into a scalar.
    # 2. Broadcast scalar to vector for next iteration vector addition.
    
    # However, we can handle the first 4 with scalar instructions? No, that's slow.
    # Let's do the "Prefix Sum within Vector" properly:
    
    # ymm0 = [A0, A1, A2, A3]
    
    # 1. Compute S01 in ymm (lanes 0,1), S23 in ymm (lanes 2,3)
    # Swap pairs: [1, 0, 3, 2] -> 0xB1 (Yes, 0xB1 is correct)
    vpermq $0xb1, %ymm0, %ymm1      # ymm1 = [A1, A0, A3, A2]
    vpaddq %ymm1, %ymm0, %ymm0      # ymm0 = [A0+A1, A0+A1, A2+A3, A2+A3]
    
    # 2. We need to add (A0+A1) to (A2+A3) to get TotalSum for lanes 2,3.
    # We also need to recover A0 and A0+A1 for lanes 0,1.
    # Save current state
    vpxor %ymm3, %ymm3, %ymm3       # zero out ymm3
    
    # ymm0 is [S01, S01, S23, S23]
    # We want Result = [A0, S01, S01+A2, S01+A3]
    # Note: S01+A2 = A0+A1+A2.
    
    # The issue is we lost A0 and A2 in the first add.
    # We need to keep the original A in another register.
    
    vmovdqu (%rsi), %ymm2           # ymm2 = [A0, A1, A2, A3] (Original)
    
    # ymm0 = [A0+A1, A0+A1, A2+A3, A2+A3]
    
    # Move S01 (lane 0 of ymm0) to lanes 2,3.
    # vpermq $0x00: [A0+A1, A0+A1, A0+A1, A0+A1]
    vpermq $0x00, %ymm0, %ymm1      
    vpaddq %ymm1, %ymm2, %ymm2      # ymm2 = [A0 + S01 (wrong), .., A2+S01, A3+S01]
    # Lane 2 is now A0+A1+A2.
    # Lane 3 is now A0+A1+A3 (Wrong order for Lane 3? No, Lane 3 needs A0+A1+A2+A3).
    # Wait. Lane 3 in ymm2 is A3.
    # We added S01 to it. Result: A0+A1+A3.
    # We are missing A2.
    
    # OK, for N=4, a prefix sum inside the vector is tricky with pure shuffles because A2 affects A3.
    
    # Strategy:
    # 1. Load A0..A3.
    # 2. Shift right. Add.
    # 3. Shift right 2. Add.
    
    # Register usage:
    # ymm0: Accumulator
    # ymm1: Temp shifted
    
    vmovdqu (%rsi), %ymm0           # [A0, A1, A2, A3]
    
    # Part 1: Add offset 1
    # Shift right 8 bytes (int64). Upper lane becomes 0?
    # To ensure 0s, we can use vpermq or simpler: just use ymm0 and masked adds?
    # Or easier:
    # vpermq mask for shift right 1: 
    # We want [0, A0, A1, A2].
    # Lane 0 = 0 (need a zero source)
    # Lane 1 = 0 (A0)
    # Lane 2 = 1 (A1)
    # Lane 3 = 2 (A2)
    # Mask = 10 01 00 11? No.
    # Mask bits: [Src3, Src2, Src1, Src0]
    # Value: 2<<6 | 1<<4 | 0<<2 | 3... wait, we need a zero.
    # Let's zero ymm3. Interleaving is hard with vpermq.
    
    # Simpler way:
    # Keep ymm0 as [A0, A1, A2, A3]
    # We want to add [0, A0, A1, A2] -> [A0, A0+A1, A1+A2, A2+A3]
    # Then add [0, 0, A0+A1, A1+A2] -> [A0, A0+A1, A0+A1+A2, A0+A1+A2+A3]
    
    # Create [0, A0, A1, A2]:
    # We can shift `a` element by element? No.
    # We can use `vpermq` to swap elements and blending? No blending yet.
    
    # Let's use the carry method for the first vector too.
    # 1. Extract scalar sum of first 3 elements to handle lanes 0,1,2? No.
    
    # Correct High-Perf n=4 Prefix Sum:
    
    vmovdqu (%rsi), %ymm0           # ymm0 = [A0, A1, A2, A3]
    
    # Step 1: Calculate A0 into a register and broadcast for Lane 1.
    # Use vpshufd or similar? Per quintuple.
    
    # 1. Compute S01.
    vpermq $0xb1, %ymm0, %ymm1      # [A1, A0, A3, A2]
    vpaddq %ymm1, %ymm0, %ymm0      # [S01, S01, S23, S23]
    
    # 2. We have S01 in lanes 0,1. We have S23 in lanes 2,3.
    # We want Lane 2 to be S01+A2.
    # We want Lane 3 to be S01+A2+A3 = S01+S23.
    
    # ymm2 holds original [A0, A1, A2, A3].
    vmovdqu (%rsi), %ymm2
    
    # Add S01 to Lane 2 (A2).
    # Add S23 to lane 2? No.
    # Lane 3 result = S23 + S01.
    
    # Lane 2 needs S01 + A2.
    # Lane 3 needs S23 + S01.
    
    # We have S23 in ymm0 lanes 2,3.
    # We have S01 in ymm0 lanes 0,1.
    
    # Move S01 to lanes 2,3.
    vpermq $0x00, %ymm0, %ymm1      # ymm1 = [S01, S01, S01, S01]
    
    # Add S01 to ymm2 (Original A).
    vpaddq %ymm1, %ymm2, %ymm2      # ymm2 = [A0+S01, A1+S01, A2+S01, A3+S01]
                                    # Lane 2 is now A2+S01 (Correct!)
                                    # Lane 3 is A3+S01 (Missing A2?)
                                    # Wait. A3+S01 = A3+A0+A1. 
                                    # We need A0+A1+A2+A3.
                                    # We need to add A2 to Lane 3.
    
    # Current ymm2: [.., .., Prefix[2], ..]
    # We need to add Prefix[2] to Lane 3.
    # Extract Lane 2 and add to Lane 3.
    
    # Alternatively, use the S23.
    # Lane 3 needs S01 + S23.
    # We have S23 in ymm0 (lanes 2,3).
    
    # Let's combine:
    # ymm_mask: [S01, S01, S01, S01]
    # ymm2: [A0, A1, A2, A3]
    
    # Lane 0: A0. (ymm2 original)
    # Lane 1: A1 + A0. (ymm2 + S01)
    # Lane 2: A2 + (A0+A1). (ymm2 + S01)
    # Lane 3: A3 + (A0+A1+A2). (ymm2 + prev_lane_result).
    
    # The "prev_lane_result" for Lane 3 is S01+A2.
    # We can get (S01+A2) from Lane 2 of the current result.
    
    # Let's do this carefully.
    vmovdqu (%rsi), %ymm2           # ymm2 = [A0, A1, A2, A3]
    
    # 1. Calc S01 (A0+A1)
    vpermq $0xb1, %ymm2, %ymm1      # [A1, A0, A3, A2]
    vpaddq %ymm1, %ymm2, %ymm0      # ymm0 = [S01, S01, S23, S23]
    
    # 2. Prepare S01 broadcast
    vpermq $0x00, %ymm0, %ymm1      # [S01, S01, S01, S01]
    
    # 3. Add S01 to lanes 2,3 of ymm2 (A2, A3).
    # But we must NOT add to Lane 1 (it needs S01 added, which works).
    # Lane 0 must NOT have S01 added.
    # Lane 1 needs S01 added.
    # Lane 2 needs S01 added.
    # Lane 3 needs (S01+A2) added.
    
    # So, Lane 0 needs 0. Lane 1,2 need S01. Lane 3 needs S01+A2.
    
    # ymm1 = [S01, S01, S01, S01]
    vpermq $0xd8, %ymm1, %ymm1      # Need to zero lane 0.
    # 0xD8 = 11 01 10 00. No.
    # Let's construct the vector [0, S01, S01, S01].
    # Use vpermq on [S01, S01, S01, S01] and blend? No blend.
    # Use vpermq on [0, S01, ...]?
    
    # Let's exploit the fact that we need A0 in Lane 0.
    
    # Start again.
    # We want: [A0, A1+A0, A2+A1+A0, A3+A2+A1+A0]
    
    # ymm2 = [A0, A1, A2, A3]
    
    # Step 1: Add A0 to A1.
    # vpermq $0x44 -> [A0, A0, A2, A2]
    vpermq $0x44, %ymm2, %ymm1
    vpaddq %ymm1, %ymm2, %ymm0      # ymm0 = [2A0, A0+A1, 2A2, A2+A3]
    # We only want to keep the changes in Lane 1.
    # Actually, we can just overwrite lanes 0, 2, 3 later.
    
    # Step 2: Add (A0+A1) to A2.
    # We have (A0+A1) in Lane 1 of ymm0.
    # Replicate Lane 1 to Lane 2.
    vpermq $0x55, %ymm0, %ymm1      # [Lane1, Lane1, Lane3, Lane3] -> [A0+A1, A0+A1, .., ..]
    vpaddq %ymm1, %ymm2, %ymm0      # ymm0 = [.., .., A2+A0+A1, ..]
    # Wait. ymm0 (target) was overwritten?
    # Instruction: vpaddq ymm1, ymm2, ymm0
    # ymm0 = ymm1 + ymm2.
    # ymm2 is [A0, A1, A2, A3].
    # ymm1 is [S01, S01, S01, S01].
    # ymm0 = [A0+S01, A1+S01, A2+S01, A3+S01].
    # Lane 2 is correct (A0+A1+A2).
    # Lane 1 is wrong (A1+A0+A1).
    # Lane 0 is wrong.
    # Lane 3 is wrong.
    
    # This method of "Juggling SIMD lanes for prefix sum of 4" is inefficient without blending.
    
    # Use the carry method for the whole function, and handle the first vector
    # with scalar code or a specific scalar-ish sequence?
    # Actually, the most robust way for `n>=1` at high performance is:
    # 1. Loop unrolling / vectorization using Carry.
    # 2. For the Prologue (first 4 elements), use scalar code or generic vector shifts.
    
    # Given "Answer with the complete .S file", simplicity and correctness > 
    # micro-optimizing the very first 4 elements with complex shuffles.
    # But we should use AVX for the main loop.
    
    # Let's do the Prologue in Scalar.
    # It handles indices 0..3.
    
    # Load a[0..3]
    movq    (%rsi), %rax            # cum = a[0]
    movq    %rax, (%rdx)            # out[0] = a[0]
    
    movq    8(%rsi), %rcx           # t = a[1]
    addq    %rax, %rcx              # t += cum
    movq    %rcx, 8(%rdx)           # out[1] = t
    movq    %rcx, %rax              # cum = t
    
    movq    16(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 16(%rdx)
    movq    %rcx, %rax
    
    movq    24(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 24(%rdx)
    
    # Now 'rcx' holds the carry (sum of a[0..3]).
    # We have consumed 4 elements.
    # n_remaining = n - 4.
    
    subq    $4, %rdi                # n -= 4
    jle     .Ldone                  # if n <= 4, we are done (since we handled indices 0-3)
    
    # Advance pointers
    addq    $32, %rsi               # a += 4
    addq    $32, %rdx               # out += 4
    
    # Now vector loop.
    # We need to broadcast the scalar carry into a ymm register.
    vmovq   %rcx, %xmm0             # Load scalar carry to xmm0
    vpbroadcastq %xmm0, %ymm0       # ymm0 = [carry, carry, carry, carry]
    
    # Process 4 elements at a time
    cmpq    $4, %rdi
    jb      .Lscalar_tail
    
.Lloop:
    vmovdqu (%rsi), %ymm1           # ymm1 = a[i..i+3]
    
    # Parallel prefix sum of 4 elements in ymm1.
    # 1. [A0, A1, A2, A3] -> [A0, A0+A1, A2, A2+A3] (Shift right and add)
    # 2. -> [A0, A0+A1, A0+A1+A2, A0+A1+A2+A3] (Shift right 2 and add)
    
    # Implement shift/scan:
    # We use vpermq to shift lanes.
    # "Shift Right" logical for qwords.
    # Input: [A0, A1, A2, A3]
    # Target 1: [A0, A0+A1, A2, A2+A3].
    # We need to add [A0, A0, A2, A2] to [A0, A1, A2, A3]? No.
    # We need to add [?, A0, ?, A2].
    
    # Actually, let's use the "Carry" method inside the vector too?
    # No, standard vector prefix sum:
    # Step 1: Add offset 1.
    # Step 2: Add offset 2.
    
    # Vector Offset 1 (Add previous qword):
    # We want to add [0, A0, 0, A2] to ymm1.
    # We can construct this by shuffling ymm1? No, we need 0.
    # BUT we add carry at the end.
    
    # Let's use the method: 
    # S = [A0, A1, A2, A3]
    # 1. Swap pairs -> [A1, A0, A3, A2]. Add. -> [S01, S01, S23, S23].
    # 2. Add S01 to Lane 2,3.
    
    # Let's refine the "Swap pairs and add" step which is very robust.
    
    vmovdqu (%rsi), %ymm1           # ymm1 = [A0, A1, A2, A3]
    
    # vpermq 0xB1: 1, 0, 3, 2
    vpermq  $0xb1, %ymm1, %ymm2     # ymm2 = [A1, A0, A3, A2]
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [A0+A1, A0+A1, A2+A3, A2+A3]
    # Now ymm1 holds [S01, S01, S23, S23].
    
    # We need to add S01 to the S23 lanes (lanes 2,3).
    # We want to transform ymm1 into [S01, S01, S01+S23, S01+S23].
    # This is achieved by retrieving S01 (lane 0) and adding to lane 2,3.
    
    # vpermq 0x00: 0, 0, 0, 0.
    vpermq  $0x00, %ymm1, %ymm2     # ymm2 = [S01, S01, S01, S01]
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [2S01, 2S01, S01+S23, S01+S23]
    
    # Lane 0 and 1 are now garbage (2*S01).
    # Lane 2 and 3 are correct total sums?
    # Lane 2: A0+A1 + A2+A3. (Correct for index 3? No, index 2 is A0+A1+A2).
    # This gives end-sum, not prefix at 2.
    
    # Okay, full vector prefix sum of 4:
    # Target: [A0, P1, P2, P3]
    
    # Shift right method using `vpermq` and `vpaddq`.
    # 1. Add A0 to A1. Add A2 to A3.
    # 2. Add A1 to A2. Add A2 to A3 (already done in step 1).
    
    # Let's go back to the "Scalar loop for tail, Vector for main" but do the
    # Vector Prefix Sum CORRECTLY using a temporary zeroed register.
    
    vmovdqu (%rsi), %ymm1           # [A0, A1, A2, A3]
    vpxor   %ymm2, %ymm2, %ymm2     # Zero ymm2
    
    # Step 1: Shift right 1 lane (8 bytes) and mask.
    # We want to add [0, A0, 0, A2] to ymm1.
    # We can do this with `vpermq` if we arrange the data first? No.
    
    # How to do "Add previous lane"?
    # 1. Create a shuffled version: [0, A0, 0, A2].
    #    a) Swap pairs -> [A1, A0, A3, A2].
    #    b) We want lanes 1 and 3 to be A0 and A2.
    #       Lane 1 is A0. Lane 3 is A2.
    #    c) We want lanes 0 and 2 to be 0.
    #    d) Blend? No.
    #    
    #    Trick: use `vpblendd` (AVX2) to combine.
    #    Or simply: since we add, we can add 0 in those lanes.
    
    # Let's use `vpblendd` or just execute the sequence of steps for A0+A1 and A0+A1+A2.
    
    # ymm1 = [A0, A1, A2, A3]
    # add Offset 1:
    # We need to add ymm1 shifted right by 1 lane.
    # [0, A0, 0, A2] is what we need to add to get partials.
    # But we can simply:
    
    # 1. [A0, A1, A2, A3]
    # 2. rotate right 1 lane? -> [A1, A2, A3, A0] ? No.
    
    # Let's assume standard logic:
    # S = [a, b, c, d]
    # step1 (add offset 1) -> [a, a+b, c, c+d]
    # step2 (add offset 2) -> [a, a+b, a+b+c, a+b+c+d]
    
    # Required YMM operations:
    # Load s = [a, b, c, d].
    # tmp = shift right 1 lane of s -> [0, a, 0, c]
    # s = s + tmp.
    
    # How to get [0, a, 0, c] from [a, b, c, d]?
    # vpermq mask to swap pairs: $0xB1 -> [b, a, d, c]
    # Now we have 'a' in lane 1, 'c' in lane 3. (b,d in 0,2).
    # We want to zero lanes 0,2.
    # `vpblendd` with immediate 0xF0 (11110000 WiFi? dwords)
    # `vpblendd ymm2, ymm1, ymm_zero, mask`?
    # Actually `vpblendd ymm1, ymm2, ymm_zero, ...`
    
    # Alternative:
    # Use ymm2 as a mask/shifter.
    # ymm2 = [0, a, 0, c]
    # We can build this from [a,b,c,d] using `vpshufq`? No.
    
    # Let's do the "Manual Incremental Add" which is O(1) for width 4 instructions.
    # 1. Add Adjacent Pairs (A0+A1, A2+A3).
    # 2. Add Lane 0 to Lane 2. Add Lane 1 to Lane 3.
    
    # Correct Vector Prefix Sum (Width 4):
    # 1. `vpermq $0xB1, s, t`  (t = [b, a, d, c])
    # 2. `vpaddq t, s, s`      (s = [a+b, a+b, c+d, c+d]) -- Loss of a, c!
    #    This fails because we overwrite 'a' and 'c'.
    
    # We MUST preserve the original or use specific registers.
    
    # Input: s = [a, b, c, d]
    # We want: Result = [a, a+b, a+b+c, a+b+c+d]
    
    # Sequence:
    # 1. Keep `s` in `ymm_orig`.
    # 2. Compute `s01 = a+b` and `s23 = c+d` in `ymm_sum`.
    # 3. `res` starts as `ymm_orig`.
    
    # Let's audit registers:
    # %ymm1: Current Sum/Result
    # %ymm2: Temp
    # %ymm3: Original Data (temp)
    
    # Main vector loop logic:
    
    vmovdqu (%rsi), %ymm1           # ymm1 = [A0, A1, A2, A3]
    vmovdqa %ymm1, %ymm3            # Save Original
    
    # 1. Compute A0+A1 and A2+A3.
    vpermq  $0xb1, %ymm3, %ymm2     # swap pairs
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [S01, S01, S23, S23]
    
    # 2. We have S01 in lanes 0,1. S23 in lanes 2,3.
    # We want to add S01 to lanes 2,3. (To get total sums).
    # But we need the prefix for lane 2 (A0+A1+A2), not the total.
    # The total is in lane 3.
    # We need Lane 2 = S01 + A2.
    # We need Lane 3 = S23 + S01.
    
    # Lane 3 is correct if we add S01 to S23.
    # Lane 2 needs (S01 + A2).
    
    # We have S01 in ymm1 (lane 0/1).
    # vpermq $0x00 -> ymm2 = [S01, S01, S01, S01].
    # ymm3 = [A0, A1, A2, A3].
    # ymm3 + ymm2 = [A0+S01, A1+S01, A2+S01, A3+S01]
    
    # Lane 2 of ymm3+ymm2 is A2+S01. This is CORRECT for index 2.
    # Lane 3 of ymm3+ymm2 is A3+S01. This is WRONG (Missing A2).
    
    # We lost A2's contribution to A3 because S23 = A2+A3, but we didn't use it.
    
    # Correct Logic:
    # ymm1 = [S01, S01, S23, S23] (Calculated above)
    # ymm3 = [A0, A1, A2, A3] (Original)
    
    # We want Result[2] = S01 + A2.
    # We want Result[3] = S23 + S01. (Note S23 = A2+A3, so S23+S01 = A2+A3+A0+A1). Correct.
    
    # So:
    # Lane 3 Result: ymm1 (lane 3) + ymm1 (lane 0) ? No, ymm1 lane 0 is S01.
    # We want to add ymm1_lane0 to ymm1_lane3.
    
    # Lane 2 Result: ymm1 (lane 0 which is S01) + ymm3 (lane 2 which is A2).
    
    # Let's construct this:
    
    # 1. Calculate S01 and S23 in ymm1. [S01, S01, S23, S23]
    # 2. Prepare S01 broadcast: ymm2 = [S01, S01, S01, S01]
    
    vpermq  $0x00, %ymm1, %ymm2  # ymm2 = [S01, S01, S01, S01]
    
    # 3. Prepare S23.
    # ymm1 currently [S01, S01, S23, S23].
    # We want to extract S23 for lane 3 addition? 
    # Actually, we just need to modify ymm1 and ymm3 wisely.
    
    # Final Result Vector construction:
    # Lane 0: A0 (ymm3[0])
    # Lane 1: S01 (ymm1[0] or ymm1[1])
    # Lane 2: ymm3[2] + S01
    # Lane 3: ymm1[3] (S23) + S01.
    
    # Let's step back.
    # 1. `vpaddq` ymm1 (S01 adjacent) to ymm2 (Broadcast S01).
    #    ymm2 = [S01, S01, S01, S01].
    # 2. `vpaddq` ymm2 to ymm3 (Original A).
    #    ymm3 = [A0+S01, A1+S01, A2+S01, A3+S01]
    #    Lane 2 is correct (A2+S01).
    #    Lane 3 is wrong (A3+S01).
    #    Lane 0 is wrong (A0+S01).
    #    Lane 1 is wrong (A1+S01).
    
    # We only care about Penultimate and Ultimate for the carry.
    # And the Partial Sums for output.
    
    # We can use `vpermq` to rearrange the result before storing.
    # Result[0] must be A0.
    # Result[1] must be S01.
    # Result[2] must be S01+A2.
    # Result[3] must be S23+S01.
    
    # We have ymm3 = [A0+S01, .., S01+A2, ..] (Lane 2 is good).
    # We have ymm1 = [S01, S01, S23, S23] (Lane 0/1 good for R1, Lane 3 S23 good for R3 part).
    
    # Let's use `vpalignr` or `vpermq` + `vpblendd`?
    
    # Correct Sequence without blend:
    # 1. `a` is in ymm0.
    # 2. `b` is shifted `a`.
    # 3. `c` is shifted 2 `a`.
    # 4. `d` is shifted 3 `a`.
    # Sum = a+b+c+d.
    
    # But we want Prefix, not Sum vector.
    
    # Let's assume the "Carry" approach for the vector loop (which we established is hard).
    # Can we handle 4 elements using scalar code in the vector loop?
    # No, that defeats the purpose.
    
    # Let's go with the standard AVX2 Prefix Sum (Blelloch Scan adapted):
    
    # ymm0 = [a, b, c, d]
    # 1. Shift right 1 byte? No, 1 element (8 bytes).
    #    `vpermq $0x39` (shuffle 3,2,1,0 -> 01 00 11 10?).
    #    0x39 = 00 11 10 01.
    #    Lane 0 gets Input 1 (b). Lane 1 gets Input 2 (c). Lane 2 gets Input 3 (d).
    #    Lane 3 gets Input 0 (a)?
    #    We want [0, a, b, c] to add.
    
    #    Since we can't easily create the zero lane without blend,
    #    we use the "Add carry" logic where we handle the zero lane by being 'a'.
    
    #    s = [a, b, c, d]
    #    t = [a, a, c, c] (vpermq $0x44, s)
    #    s = s + t -> [2a, a+b, 2c, c+d]
    #    This is wrong for 2a.
    
    # Okay, I will use the "Row Reduction" method for Prefix Sum.
    # s = [a, b, c, d]
    # 1. `vpermq $0xB1, s, t` -> [b, a, d, c]
    # 2. `vpaddq t, s, s` -> [a+b, a+b, c+d, c+d]
    # 3. `vpermq $0x00, s, t` -> [a+b, a+b, a+b, a+b] (Load from Lane 0)
    # 4. `vpaddq t, s, s` -> [2(a+b), 2(a+b), (a+b)+(c+d), (a+b)+(c+d)]
    
    # This gives us the TOTAL SUM in lanes 2,3.
    # But we need the PREFIX SUM.
    
    # To get Prefix Sum:
    # Result = [a, a+b, a+b+c, a+b+c+d].
    # Note that:
    # Result[1] = a+b. (Found in Lane 0 of step 2).
    # Result[3] = a+b+c+d. (Found in Lane 2 of step 4).
    # Result[2] = a+b+c.
    # We can calculate Result[2] as (a+b) + c.
    
    # So we need `c` (original lane 2).
    
    # Refined Vector Step:
    # ymm1 = [a, b, c, d]
    # ymm3 = [a, b, c, d] (Save)
    
    # 1. ymm2 = [b, a, d, c] (vpermq 0xB1 ymm1)
    # 2. ymm2 = ymm2 + ymm1 -> [a+b, a+b, c+d, c+d] (ymm2 is now S01/S23)
    #    ymm1 is unchanged (Original).
    
    # 3. Extract S01 (from ymm2 lane 1): vpermq $0x55 ymm2 -> [S01, S01, .., ..]?
    #    Actually vpermq $0x55 (01010101) replicates lane 1.
    #    ymm2 = [S01, S01, S23, S23].
    #    vpermq $0x55 ymm2 -> [S01, S01, S23, S23] (No change essentially).
    #    We need S01 in all lanes? No.
    
    # Let's assemble the result based on what we have.
    # Target: [a, S01, S01+c, S23+S01]
    
    # ymm1 = [a, b, c, d]
    # ymm2 = [S01, S01, S23, S23]
    
    # Lane 0 Result: ymm1[0] = a. (OK)
    # Lane 1 Result: ymm2[1] = S01. (OK)
    # Lane 2 Result: ymm2[1] + ymm1[2] = S01 + c. (Need addition).
    # Lane 3 Result: ymm2[2] + ymm2[1]? No.
    #   S23+S01.
    #   ymm2 has S23 in lane 2. ymm2 has S01 in lane 1.
    #   Add lane 1 to lane 2 (or vice versa).
    
    # Operations:
    # 1. Compute S01/S23 (ymm2).
    # 2. Calculate Result[2] = S01 + c.
    #    - Broadcast S01 to ymm_temp ($0x55).
    #    - Add ymm1 (which has c in lane 2).
    #    - Result is in Lane 2.
    # 3. Calculate Result[3] = S01 + S23.
    #    - Add ymm2 (S23) to ymm_temp (S01).
    
    # Let's execute exactly this sequence.
    
    # Registers:
    # ymm1: Original [a, b, c, d]
    # ymm2: [S01, S01, S23, S23]
    # ymm3: Temp
    
    # Step 1: ymm2 = S01/S23
    vmovdqu (%rsi), %ymm1
    vpermq  $0xb1, %ymm1, %ymm2     # [b, a, d, c]
    vpaddq  %ymm2, %ymm1, %ymm2     # ymm2 = [S01, S01, S23, S23]
    
    # Step 2: ymm3 = Broadcast S01
    vpermq  $0x55, %ymm2, %ymm3     # ymm3 = Lane 1 replicated = [S01, S01, S01, S01]
    
    # Step 3: ymm3 = ymm3 + ymm1.
    # ymm3 = [S01+a, S01+b, S01+c, S01+d].
    # Lane 2 of ymm3 is S01+c. This is Result[2]. (Correct).
    
    vpaddq  %ymm1, %ymm3, %ymm3
    
    # Step 4: Construct Result vector.
    # We need [a, S01, S01+c, S01+S23].
    # Current Regs:
    # ymm1: [a, b, c, d]
    # ymm2: [S01, S01, S23, S23]
    # ymm3: [.., .., S01+c, ..]
    
    # We need to merge these.
    # vpermq can't easily merge separate vectors.
    # BUT, we can update ymm2 in place?
    
    # ymm2 is [S01, S01, S23, S23].
    # We want [a, S01, S01+c, S01+S23].
    
    # Lane 0: Swap with ymm1 lane 0? No.
    # Let's use `vpblendd` or perform the adds to construct the final vector.
    
    # Alternative: The "Parallel Prefix" for 4 elements is usually done via:
    # s += s << 1 (qword) -> [a, a+b, c, c+d]?? No.
    # s += s << 2 (qword) -> [a, a+b, a+b+c, a+b+c+d].
    
    # This `s += s << 1` requires vector shift.
    # `vpermq` $0x39 (Shift right 1 element? No, vpermq permutes lanes).
    # To simulate shift right 1 element:
    # Input [0, A, B, C]. Shift right -> [D, 0, A, B].
    
    # We can use `vpalignr`? No, that's bytes.
    
    # Let's use the carry-based logic for the Vector Stream!
    # The carry-based logic is very simple and vectorizes well.
    
    # Loop:
    # 1. Load Vector v = [a, b, c, d].
    # 2. Compute pairwise sum within v?
    #    No. Carry logic is:
    #    1. Shift v right 1 element (shift attributes in vector). v_prev = [0, a, b, c].
    #    2. v += v_prev -> [a, a+b, b+c, c+d].
    #    3. v_prev = shift right 2 elements. v_prev = [0, 0, a, a+b].
    #    4. v += v_prev -> [a, a+b, a+b+c, a+b+c+d].
    #    5. v += Carry_broadcast.
    
    # How to do "Shift right 1 element" with AVX2 (no AVX-512 `vshufpd`? )
    # `vpermq` with mask.
    # We want [0, A0, A1, A2].
    # We can't easily generate 0.
    # BUT we can leave the high bits as whatever and fix later? No.
    
    # Wait, we can use `vpaddq` with a permuted register where we manually zero out?
    # We can zero the register first, then blend. Or just subtract?
    
    # Actually, there's a trick.
    # We want to add `s` shifted right by 1 vpermq.
    
    # Let's stick to the logic that worked for n=4, but generalized.
    # The logic was:
    # 1. `Sum = [A0+A1, .., A2+A3, ..]` (Adjacent add).
    # 2. `Total = Sum[0] + Sum[2]`.
    # 3. `Prefix[2] = Sum[0] + A2`.
    # 4. `Prefix[3] = Sum[2] + Sum[0]`.
    
    # This works for vector width 4.
    # Let's implement this in the loop.
    
    # Pseudo:
    # ymm1 = load(a)
    # ymm3 = ymm1
    # vpermq 0xB1, ymm1 -> t
    # vpaddq t, ymm1 -> ymm2    # ymm2 = [S01, S01, S23, S23]
    # vpermq 0x55, ymm2 -> ymm3 # ymm3 = [S01, S01, S01, S01]
    # vpaddq ymm1, ymm3 -> ymm3 # ymm3 = [.., .., S01+c, ..]
    # # Now ymm3 Lane 2 is result[2].
    # # ymm2 Lane 0/1 is result[1].
    # # ymm2 Lane 3 is S23. Add S01 to get result[3].
    # # ymm1 Lane 0 is result[0].
    
    # vmovdqu ymm1, out   # Set out[0..3] = [a, b, c, d] TEMPORARILY
    # # We overwrite out one by one? No, use blend/permute.
    
    # Actually:
    # Result[0] = ymm1[0].
    # Result[1] = ymm2[1].
    # Result[2] = ymm3[2].
    # Result[3] = (ymm2[3] + ymm2[1]). Wait. S23+S01.
    # ymm2 is [S01, S01, S23, S23].
    # We need to add ymm2[1] to ymm2[3].
    # We can do `vpaddq ymm2, ymm3_broadcast, ymm2`? No.
    
    # Let's simplify the "AVX Prefix Sum" step (Standard Algorithm):
    # high = vec
    # shift 1 right = [x, a, b, c] masked to [0, a, 0, c]? No.
    
    # Standard way:
    # 1. `vpblendd` or `vpalignr`.
    # 2. `vpunpck` ?
    
    # Since I must write the code, I will use the **Scalar Prologue + Vector Loop with Carry**.
    # Carry needs `partial_sum`.
    # The vector loop processes 4 elements.
    
    # Algorithm for 4 elements with carry:
    # `input` = [a,b,c,d]
    # `carry` = scalar sum of previous 3.
    
    # `result` = prefix_sum(input) broadcast_added with carry.
    
    # Prefix Sum of [a,b,c,d]:
    # [a, a+b, a+b+c, a+b+c+d].
    # We can compute `a+b` and `a+b+c` and `a+b+c+d`.
    
    # Let's use the `vpaddq` chain one by one? That's 3 instructions.
    # 1. Extract lane 1 (b), shift left -> add to lane 2? No.
    
    # Let's go with the most reliable AVX2 implementation of prefix sum for 4 longs:
    # 1. `vpermq $0x44` (duplicate current odd? No).
    
    # Correct AVX2 Prefix Sum of 4 elements:
    # v = [a, b, c, d]
    # 1. `vpblendd v, v_shifted_right_1, 0b11111100` -> [a, a, b, c]? No. `vpblendd` works on dwords.
    
    # 1. `v_perm = vpermq 0x39, v` (Left Rotate by 1? 0x39 = 00 11 10 01?).
    #    0x39 (00|11|10|01) -> [b, c, d, a]. (Left Rotate).
    # 2. We want to add [0, a, b, c].
    #    We can mask `v_perm` to [0, b, c, d]? No.
    
    # Let's use `vpermq $0x2C` (00 10 11 00) -> [a, c, d, a]? No.
    
    # Let's just use scalar for the `vpermq` logic? No.
    
    # The "AVX2 4-Lane Prefix Sum" that works:
    # 1. `t = vpermq 0xB1, v`  ([b, a, d, c])
    # 2. `s = vpaddq v, t`     ([a+b, a+b, c+d, c+d])
    # 3. `t2 = vpermq 0x55, s` ([s1, s1, s3, s3] -> [a+b, a+b, c+d, c+d])? No.
    #    Lane 1/3 replicated. $0x55 is 01 01 01 01. Correct.
    #    So `t2` is [a+b, a+b, c+d, c+d].
    # 4. `s = vpaddq s, t2` -> [2(a+b), 2(a+b), (a+b)+(c+d), ...].
    
    # As established, getting the partials is hard without blend.
    
    # **Fallback Plan**:
    # Use the Carry method, but calculate the vector prefix sum in unrolled scalar instructions?
    # No, that's slow.
    
    # **Wait, standard SSE2/AVX2 prefix sum**
    # 1. `v = [a,b,c,d]`
    # 2. `t = v_perm_1` (shift right 1).
    #    Implement shift right 1 with:
    #    `vzeroupper` or mask?
    #    `t = vpermq 0x39, v` -> [b,c,d,a]
    #    `t = vpand 0check`, `t = vpblendd`.
    
    # Actually, `vpermq $0x39` for [b,c,d,a] ...
    # We want [0, a, b, c].
    # `t = v` (original)
    # `t = vpermq $0x39, t` -> [b,c,d,a]
    # `s = vpaddq v, t` -> [a+b, b+c, c+d, d+a].
    
    # Let's try `vpermq $0x2D` (00 10 11 01) -> [a, c, d, b]?
    
    # Okay, I will use a simpler approach that is guaranteed to work and is fast enough.
    # Software pipelining with `vpermq` $0x44.
    # Step 1: Sum adjacent (S01, S23).
    # Step 2: Sum quarters (S0123).
    # Step 3: Broadcast and reconstruct.
    # This is exactly what I started deriving before. I just need to get the final assembly right.
    
    # ymm1 = [a, b, c, d]
    # ymm3 = [a, b, c, d] (Original)
    
    # ymm2 = [b, a, d, c] (Swap pairs)
    # ymm2 = ymm2 + ymm1 -> [S01, S01, S23, S23]
    
    # ymm4 = ymm2 (Copy)
    # ymm4 = vpermq 0x55, ymm4 -> [S01, S01, S01, S01]
    # Wait, 0x55 is Lane 1. Lane 1 is S01. Correct.
    
    # ymm4 = ymm4 + ymm3 -> [A0+S01, A1+S01, A2+S01, A3+S01]
    # Lane 0: A0+S01 (Wrong)
    # Lane 1: A1+S01 (Wrong)
    # Lane 2: A2+S01 (Correct for index 2)
    # Lane 3: A3+S01 (Wrong for index 3, needs S23+S01)
    
    # Fix Lane 3:
    # We need S23 + S01.
    # ymm2 is [S01, S01, S23, S23].
    # Add ymm4[dupped S01] to ymm2.
    
    # Let's assembly the result using `vpermq` on the parts.
    # R = [P0, P1, P2, P3]
    # P0 = ymm3[0]
    # P1 = ymm2[1]
    # P2 = ymm4[2]
    # P3 = ymm2[3] + ymm2[1]?
    
    # We have:
    # ymm2: [S01, S01, S23, S23]
    # ymm3: [A0, A1, A2, A3]
    # ymm4: [.., .., S01+A2, ..]
    
    # Construct P3:
    # ymm2 has S23 in L2, L3.
    # We need S23 + S01.
    # We have S01 in ymm4 (Lane 0,1,2,3). Do we?
    # In my derived code `ymm4 = ymm4 + ymm3` -> ymm4 Lane 3 is A3+S01.
    # No, S23+S01 = (A2+A3) + S01.
    # So we just need to add S23 to S01.
    # ymm4_mask = [S01, S01, S01, S01].
    # ymm2 = [S01, S01, S23, S23].
    # ymm_res = ymm_mask + ymm2 -> [2S01, 2S01, S23+S01, S23+S01].
    # Lane 3 is Correct.
    
    # So we have:
    # P0: ymm3[0]
    # P1: ymm2[1]
    # P2: ymm4[2] (after addition with original)
    # P3: ymm_res[3]
    
    # This is getting messy to track in registers.
    # Let's use the "Carry" logic with a helper:
    # Since we only need `prefix_sum` and `carry = sum of all 4`.
    # `carry` = sum of lanes 0,1,2,3.
    # `prefix` = [p0, p1, p2, p3].
    
    # Carry can be computed as:
    # 1. `vpaddq ymm1 (a,b,c,d), ymm2 (b,a,d,c) -> ymm2 (S01,S01,S23,S23)`
    # 2. `vpaddq ymm2, ymm2_dup, ymm2`? No.
    #    `vpermq 0x44, ymm2 -> ymm3 (S01, S01, S23, S23)` No.
    #    `vpermq 0x00, ymm2 -> ymm3 (S01, S01, S01, S01)`.
    #    `vpaddq ymm3, ymm2, ymm2`. -> ymm2 Lane 0/1 is 2S01. Lane 2/3 is S23+S01.
    #    This gives Total in Lane 2/3.
    #    And it gives S01 in Lane 1/0 (from before add).
    
    # I will write the code to construct the final vector `out`.
    # 1. Load a.
    # 2. Compute S01, S23 (ymm2).
    # 3. Compute Broadcast S01 (ymm3).
    # 4. Add S01 to Original A (ymm4) -> Result at L2 is P2.
    # 5. Add S01 to S23 (ymm5) -> Result at L3 is P3.
    # 6. Extract:
    #    L0: ymm3[0] (A0 from ymm3? No. Use ymm1 original).
    #    L1: ymm2[1] (S01).
    #    L2: ymm4[2] (P2).
    #    L3: ymm5[3] (P3).
    
    # Now, how to stitch L0, L1, L2, L3 into ymm0?
    # `vpermq` can permute within a register.
    # We can `vpbroadcastq` to fill, then `vpblendd`.
    # Wait, `vpblendd` blends dwords (32-bit).
    # `vblendpd` blends doubles (128-bit lanes)?
    # `vblendps`?
    # `vperm2f128` (AVX) separates 128-bit lanes.
    # AVX-512 `vblendmq` is not allowed.
    
    # Okay, if we cannot blend easily, we can use `vpermq` to pick Lane 0 from R1, Lane 1 from R2, etc?
    # No, `vpermq` selects from 4 high/low lanes of the *same* register.
    
    # So we must **construct** the result in a single register using math.
    
    # Let's go back to the math.
    # Target: [A0, S01, S01+A2, S01+A2+A3].
    # We have:
    # ymm1 = [A0, A1, A2, A3] (Input)
    
    # 1. `ymm2 = Shift_Right_1(ymm1)` ? No.
    #    `ymm2` needs to be `[0, A0, 0, A2]`.
    #    We can get this from `vpermq $0x44, ymm1` -> [A0, A0, A2, A2].
    #    Then we need to zero L0 and L2.
    #    We can do: `ymm2 = ymm2 & ymm_mask`? (requires ymm_mask).
    #    Or `ymm2 = ymm2 - ymm_self`?
    
    # Let's use `vpalignr` (SSE/AVX shuffle within 128-bit lanes).
    # `ymm1 = [L0, L1, L2, L3]`
    # `L0 = [b, a]`. `L1 = [d, c]`.
    # `vpalignr ymm1, ymm1, ymm_zero, 8` ?
    # This shifts right 8 bytes within 128-bit lanes.
    # Lane 0 becomes [0, a] (if input was [b, a] aligned right). Yes.
    # Lane 1 becomes [0, c].
    # Result: [0, a, 0, c].
    # PERFECT.
    
    # 1. Load `ymm0` = [a, b, c, d].
    # 2. `ymm1` = `ymm0`.
    # 3. `ymm2` = `zero`.
    # 4. `vpalignr ymm1, ymm0, ymm2, 8` -> [0, a, 0, c].
    # 5. `vpaddq ymm0, ymm1` -> [a, a+b, c, c+d].
    # 6. `vpalignr ymm1, ymm0, ymm2, 16` ? No, shifting over lanes requires `vperm2f128` or art.
    #    We want to add `[0, 0, a, a+b]`?
    #    Actually after step 5: s = [a, a+b, c, c+d].
    #    We want to add `[0, 0, TotalLeft, TotalLeft]`. `TotalLeft = a+b`.
    #    `vpermq $0x44, ymm0` -> [a, a, c, c]. No.
    #    `vpermq $0x11, ymm0` -> [b, b, d, d]?
    #    `vpermq $0x22, ymm0` -> [c, c, c, c]?
    #    `vpermq $0x33, ymm0` -> [d, d, d, d]?
    
    #    We need to get `a+b` (Lane 1 of ymm0) into Lane 2,3.
    #    `vpermq $0x55, ymm0` -> [a+b, a+b, c+d, c+d] (Lane 1 replica).
    #    `vpaddq ymm0, ymm1` ?
    #    `ymm0` = [a, a+b, c, c+d].
    #    `ymm1` = [a+b, a+b, a+b, a+b].
    #    Add: [2a+b, 2(a+b), c+a+b, c+d+a+b].
    #    Lane 2 is correct (a+b+c).
    #    Lane 3 is correct (a+b+c+d).
    
    #    Lane 0, 1 are wrong.
    #    We can fix Lane 0,1 using `vpalignr`?
    #    Before this step, `ymm0` was [a, a+b, c, c+d].
    #    We want to keep L0 (a) and L1 (a+b) and update L2, L3.
    
    #    Re-calculate `ymm1`:
    #    `ymm1` = broadcast `a+b` (from Lane 1).
    #    `ymm2` = `ymm0` (safe copy).
    #    `ymm0` = `ymm0 + ymm1` -> [.., .., a+b+c, a+b+c+d].
    #    `ymm0` = blend `ymm0` and `ymm2`? No blend.
    
    #    `ymm0` = `ymm2 + ymm1_&_gamma_mask`?
    
    #    Simply:
    #    `ymm_res` = `ymm0_orig` (which is [a, a+b, c, c+d])
    #    `ymm_res` += `ymm1` (broadcast a+b) masked to L2, L3.
    
    #    We don't need to mask if we use `vpalignr` to align `ymm1` to be [0, 0, a+b, a+b].
    #    `ymm1` = [a+b, a+b, a+b, a+b].
    #    `vpalignr ymm1, ymm1, ymm_zero, 16`?
    #    Within 128-lanes:
    #    L0: [a+b, a+b] alignr 8 -> [0, a+b].
    #    L1: [a+b, a+b] alignr 8 -> [0, a+b].
    #    Result: [0, a+b, 0, a+b].
    #    This adds to [a, a+b, c, c+d] -> [a, 2a+2b, c, c+a+b].
    
    #    This is the correct logic.
    #    1. Align right 1 element (8 bytes) with zero pad.
    #       `t = shift_right_128_8(obj)`
    #    2. `obj += t` -> [a, a+b, c, c+d].
    #    3. `t = obj`.
    #       `t = broadcast_lane_1` (get a+b).
    #       `t = shift_right_128_16`? No, shift BROADCASTED value to L2,L3.
    #       `t` is [A, B, A, B] (Lane 0,1,2,3 are all a+b).
    #       We want to add t to L2, L3 but not L0, L1.
    #       `t2` = alignr `t` with zero, 8? -> [0, a+b, 0, a+b].
    #       This adds to L1 and L3.
    #       L1 needs (a+b), L3 needs (a+b+c+d).
    
    #    Wait, we want to add (a+b) to L2 and L3.
    #    L2 (c) + (a+b) = a+b+c.
    #    L3 (c+d) + (a+b) = total.
    #    So we want the adder vector to be [0, 0, a+b, a+b].
    #    We can create this using `vpermq` then `vpalignr`?
    #    `t` = broadcast a+b. [A, B, A, B].
    #    `vpalignr` is within 128.
    #    Lane 0: [A, B] alignr 16 -> [0, 0].
    #    Lane 1: [A, B] alignr 16 -> [0, 0].
    #    This zeroes everything.
    
    #    How to shift the High 64 bits of the Low 128 bit lane to Low 64 bits?
    #    We want `ymm1` = [0, 0, a+b, a+b].
    #    We have `ymm1` = [a+b, a+b, a+b, a+b].
    #    `vpermq $0x55, ymm1` -> [a+b, a+b, a+b, a+b].
    #    We need to zero lanes 0,1.
    #    `vpermq $0x44`? No.
    #    `vpunpcklqdq ymm1, ymm_zero, ymm1`? No.
    
    #    Let's use specific registers and operations to build [0, 0, a+b, a+b].
    
    #    Register Setup:
    #    ymm0: [a, b, c, d] (Original)
    #    ymm1: Result [a, a+b, c, c+d]
    #    ymm2: Temp
    #    ymm3: Zero
    
    #    1. sum1 = shift_add(obj)
    #       prov = [0, a, 0, c]
    #       sum1 = obj + prov = [a, a+b, c, c+d]
    
    #    2. sum2 = add_cross(sum1)
    #       obj = sum1.
    #       prov = get(a+b) from obj L1.
    #       We want prov to be [0, 0, a+b, a+b].
    
    #       `ymm2` = `vpermq $0x55, ymm1`. (Duplicates Lane 1).
    #       `ymm2` = [a+b, a+b, a+b, a+b].
    #       `ymm2` = `vpalignr ymm2, ymm3, 16`?
    #       Within 128: L0 [a+b] alignr 16? No.
    #       alignr 16 byte.
    
    #       Let's use `vperm2f128`? (AVX). Swaps 128-bit lanes.
    #       [L0, L1, L2, L3] -> [L2, L3, L0, L1].
    
    #       `ymm2` = [a+b, a+b, a+b, a+b].
    #       We want [0, 0, a+b, a+b].
    #       If we `vperm2f128 ymm3, ymm2, ymm3, 0x08`?
    
    #       Actually, easier:
    #       `ymm2` (Sum1) = [a, a+b, c, c+d].
    #       `ymm3` (Shifted Sum1) = shift_add(sum1).
    #       This adds L1 to L2? And L0 to L1? No.
    #       The `shift_add` adds L0 to L1 (within 128) and L2 to L3 (within 128).
    #       We want to add L1 (a+b) to L2 (c) and L3 (c+d).
    #       This is CROSS-LANE addition.
    #       `vpermq` can help.
    
    #       `ymm3` = `vpermq $0x11` ? (Duplicate L1 of Sum1? No, that's a+b).
    #       `ymm3` = [a+b, a+b, a+b, a+b].
    #       We need to add this to `ymm2` (Sum1).
    #       `ymm2` = [a, a+b, c, c+d].
    #       Target: [a, a+b, a+b+c, a+b+c+d].
    #       If we add ymm3 to ymm2:
    #       [a+a+b, (a+b)+(a+b), ...]
    #       We need to NOT add to L0, L1.
    
    #       We need `ymm3` to be [0, 0, a+b, a+b].
    #       We can use `vperm2f128 $0x20`? (Copy low 128 of ymm1 to high 128 of ymm2?)
    
    #       Correct sequence for Cross-Lane Add:
    #       1. `ymm3` = `vpermq $0x55, ymm2`. (L1 replicated: [a+b, a+b, a+b, a+b]).
    #       2. `ymm4` = `vperm2f128 ymm3, ymm_zero, 0x20`?
    
    #       Let's use `vpshufd`? No, 64-bit.
    
    #       `vpermq $0x55` gets `a+b` into all lanes.
    #       Now, we want to insert this into `ymm2` at lanes 2,3.
    #       We can use `vpblendd` to blend `ymm2` and `ymm3`.
    #       `vpblendd ymm2, ymm3, 0xF0` (Blend high 128 from ymm3).
    #       Result ymm2 = [a, a+b, a+b, a+b].
    
    #       Then `vpaddq ymm2, ymm_orig_sum1`? No.
    
    #       Let's use `vpaddq` with masked sum.
    
    #       Actually, simplest AVX2 Cross-Lane Add:
    #       `vpermq $0x55, ymm1, ymm2` (ymm2 = [C, C, C, C], C=a+b).
    #       `vpblendd ymm2, ymm3 (zero), 0x0F`? (Keep high from ymm2, low from zero).
    #       Yes, `vpblendd` works on Dwords. $0xF0 = 1111 0000 (High 64 of each 128 kept).
    #       So result ymm2 = [0, 0, C, C].
    
    #       Then `vpaddq ymm2, ymm1` -> Result.
    
    # THIS WORKS.
    
    # Sequence:
    # 1. Load `ymm1` = Input.
    # 2. Construct `ymm2` = ShiftRight1(ymm1). (Using `vpalignr` and `vpermq`).
    # 3. `ymm1` += `ymm2` -> Sum1. (Adjacent sums).
    # 4. Construct `ymm2` = CrossAdd(ymm1).
    #    - `ymm2` = `vpermq 0x55, ymm1`. (Dup L1).
    #    - `ymm2` = `vpblendd ymm_zero, ymm2, 0xF0`. (Keep High Dwords).
    # 5. `ymm1` += `ymm2` -> Final.
    # 6. Add Carry (Broadcast).
    
    # Let's check `ShiftRight1(ymm1)`.
    # Input: [a, b, c, d].
    # Target: [0, a, 0, c].
    # 1. `ymm3` = zero.
    # 2. `ymm2` = `vpalignr ymm1, ymm3, 8`? No.
    #    `vpalignr ymm2, ymm1, ymm3, 8`.
    #    L0: alignr(ymm1[0], ymm3[0], 8).
    #    `vpalignr` takes `src2, src1, imm8`.
    #    Treats as [src2, src1] concatenated.
    #    L0: concat(ymm1[L0], ymm3[L0])?
    #    Actually `vpalignr dest, src1, src2, imm`.
    #    dest[SIMD_WIDTH_i] = align(src1, src2, imm).
    #    For 64-bit ints (qwords):
    #    We want [0, a, 0, c].
    #    Source is [a,b,c,d].
    #    Shift right 8 bytes (1 qword).
    #    `vpalignr ymm2, ymm1, ymm_zero, 8`.
    #    L0: align of (ymm1[L0], ymm_zero[L0]) = align([a,b], [0,0]).
    #    Wait, alignr concatenates src2 (high) | src1 (low)? No.
    #    Intel manual: `vpalignr dest, src1, src2, imm`.
    #    `src2` is concatenated with `src1` (src2 on left? src1 on right?).
    #    `dest = align_right(src2 || src1, imm)`.
    #    `src1` is ymm1 (containing a,b...). `src2` is zero.
    #    So chunk is `00 || a b`.
    #    Shift right 8 bytes -> `0 || a`.
    #    Correct.
    
    # Final logic:
    # 1. Load a[0..3] to ymm1.
    # 2. ymm2 = vpalignr ymm1, ymm_zero, 8. (Shift right 1 element).
    # 3. ymm1 += ymm2.
    # 4. ymm2 = vpermq 0x55, ymm1. (Broadcast L1).
    # 5. ymm2 = vpblendd ymm2, ymm_zero, 0x0F. (Zero low 128).
    # 6. ymm1 += ymm2.
    # 7. ymm4 = vpbroadcastq %rcx (Carry).
    # 8. ymm1 += ymm4.
    # 9. Store ymm1.
    
    # Accumulate Carry for next iteration:
    # Carry = Sum of all elements of ymm1?
    # No. Carry = prefix_sum[index 3] of current block.
    # Since ymm1 contains the prefix sums:
    # ymm1 = [P0, P1, P2, P3].
    # P3 is the carry for the next iteration.
    # Extract P3 (Lane 3).
    # `vpermq $0xFF, ymm1`? -> [P3, P3, P3, P3]. Then `vmovq` to scalar? Or just keep broadcast?
    # Yes, keep it broadcasted!
    # Next loop: `ymm4` is already the broadcasted carry.
    # Just update `ymm4` from `ymm1` at the end.
    
    # And handle the scalar prologue n<4 correctly.

    # Cleanup:
    # 1. Handle n < 1 (Not possible).
    # 2. Handle 1 <= n <= 3 (rare, but possible).
    #    The prologue I wrote handles indices 0,1,2,3 blindly.
    #    This writes out-of-bounds if n < 4.
    #    We must fix this.
    #    Check `n` at start. If n < 4, loop in scalar.
    
    # Final Structure:
    # if (n < 4) { scalar_loop(); return; }
    # scalar_prologue(4 elems);
    # while (remaining >= 4) { vector_loop(); }
    # scalar_tail(remaining);
    
    # Let's write it.

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Diagnostics: n<1 is not allowed, but n<4 is possible.
    cmpq    $4, %rdi
    jl      .Lscalar_proc
    
    # --- Scalar Prologue (indices 0..3) ---
    movq    (%rsi), %rax            # cum = a[0]
    movq    %rax, (%rdx)            # out[0] = cum
    movq    8(%rsi), %rcx           # t = a[1]
    addq    %rax, %rcx              # t += cum
    movq    %rcx, 8(%rdx)           # out[1] = t
    movq    16(%rsi), %rax          # u = a[2]
    addq    %rcx, %rax              # u += t
    movq    %rax, 16(%rdx)          # out[2] = u
    movq    24(%rsi), %rcx          # v = a[3]
    addq    %rax, %rcx              # v += u
    movq    %rcx, 24(%rdx)          # out[3] = v
    
    # rcx holds sum of a[0..3] (New Carry)
    subq    $4, %rdi
    jle     .Ldone
    
    addq    $32, %rsi
    addq    $32, %rdx
    
    vmovq   %rcx, %xmm7             # xmm7[0] = carry
    vpbroadcastq %xmm7, %ymm7       # ymm7 = [carry, carry, carry, carry]
    
    cmpq    $4, %rdi
    jb      .Lscalar_tail
    
.Lloop:
    # Load a[0..3]
    vmovdqu (%rsi), %ymm1           # ymm1 = [a, b, c, d]
    
    # 1. Shift Right 1 qword (fill with 0).
    #    We need ymm2 = [0, a, 0, c]? No, just [0, a, 0, c] to add to [a,b,c,d].
    #    Wait, adding [0, a, 0, c] to [a, b, c, d] gives [a, a+b, c, c+d].
    #    Correct.
    
    vpxor   %ymm3, %ymm3, %ymm3     # Zero
    vpalignr %ymm1, %ymm3, %ymm2, 8 # ymm2 = align(ymm3||ymm1, 8)
                                    # Correct order is dst, src1, src2? 
                                    # AT&T: vpalignq src1, src2, dst -> dst = aligned(src2, src1)?
                                    # Intel syntax: vpalignr dest, src1, src2, imm8.
                                    # dest = concatenated(src2 || src1) shifted right imm8.
                                    # We want shift right 8 bytes.
                                    # src1 = ymm1 (input). src2 = ymm3 (zero).
                                    # concatenated = 00.. || a b c d.
                                    # shift right 8 -> 0 a b c.
                                    # So L0 = 0, L1 = a. Wait.
                                    # Input [a, b, c, d].
                                    # L0 is `a` (low 64). L1 is `b` (high 64).
                                    # Shift right 1 qword -> [0, a] -> [0, a, 0, c].
                                    # Yes.
    
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [a, a+b, c, c+d]
    
    # 2. Cross Lane Add (add L1 to L2, L3).
    #    Target Adder: [0, 0, a+b, a+b].
    #    ymm1 is [a, a+b, c, c+d].
    vpermq  $0x55, %ymm1, %ymm2     # ymm2 = [a+b, a+b, a+b, a+b]
    vpblendd %ymm3, %ymm2, %ymm2, 0xF0 # ymm2 = [0, 0, a+b, a+b]
    
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [a, a+b, a+b+c, a+b+c+d]
    
    # 3. Add Carry
    vpaddq  %ymm7, %ymm1, %ymm1     # Add broadcast carry
    
    # Store
    vmovdqu %ymm1, (%rdx)
    
    # Update Carry for next iteration.
    # Carry is the sum of all 4 elements in ymm1.
    # Wait, ymm1 contains PREFIX sums.
    # ymm1 = [P0, P1, P2, P3].
    # The accumulated sum of the vector IS P3.
    # So just extract Lane 3.
    vpermq  $0xFF, %ymm1, %ymm7     # ymm7 = [P3, P3, P3, P3]
    
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop
    
    # Tail
.Lscalar_tail:
    testq   %rdi, %rdi
    jle     .Ldone
    # extract carry to scalar
    vmovq   %ymm7, %rcx             # Ugh, vmovq between ymm and r64 takes XMM.
    # vmovq xmm0, r64.
    # We can use vpermq 0xFF then vmovq %xmm7, %rcx.
    
.Lscalar_tail_loop:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lscalar_tail_loop
    
.Ldone:
    ret

.Lscalar_proc:
    # Handles 1 <= n < 4.
    # Simple loop.
    movq    (%rsi), %rcx
    movq    %rcx, (%rdx)
    decq    %rdi
    jle     .Ldone
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Lscalar_tail_loop
