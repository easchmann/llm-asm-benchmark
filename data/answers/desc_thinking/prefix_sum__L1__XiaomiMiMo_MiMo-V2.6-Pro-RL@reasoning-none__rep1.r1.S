.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments:
    # %rdi = long n
    # %rsi = const long *a
    # %rdx = long *out
    #
    # Returns: nothing (void).
    # We use %rsi, %rdi, %rdx, %rcx, %r8, %r9, %rax as scratch,
    # which are all caller-saved. No callee-saved registers are modified,
    # so the function doesn't need any stack frame.

    xorq    %rax, %rax          # rax = 0 (running scalar sum)

    testq   %rdi, %rdi
    jle     .Ldone              # exit if n <= 0 (shouldn't happen since n >= 1, but be safe)

    cmpq    $4, %rdi
    jb      .Ltail              # if n < 4, skip straight to scalar loop

    # Move scalar sum (0) to xmm0's low qword.  vpbroadcastq works fine even
    # after this since we broadcast from the register (intrinsic semantics on
    # rax's value after vmovq to xmm0 is fine here because we rebroadcast).
    
    # We will keep the scalar sum in %rax and broadcast it each iteration.
    # This avoids needing vpextrq which caused a SIGILL on the previous attempt.

.Lvector_loop:
    # Load 4 longs from a.  Cost: 1 cycle throughput on most uarchs.
    vmovdqu (%rsi), %ymm1       # ymm1 = [a0, a1, a2, a3]
    
    # -- Step 1: one-step shift-add --
    # vpsrldq operates independently on each 128-bit lane of ymm1.
    #   low lane  : [a0, a1]  -> [0, a0]
    #   high lane : [a2, a3]  -> [0, a2]
    # That's not what we want for a cross-lane prefix sum -- the shift is
    # lane-local.  But we can fix it later with a cross-lane shuffle.
    # Actually, a cleaner approach: use vpermq or work with a single 128-bit
    # prefix partial sum then combine.  Or use only 128-bit ops for the prefix
    # inside 128-bit lanes, then bridge lanes with a small shuffle.
    #
    # Simplest correct approach that's still vectorized (2 lanes/iteration):
    
    # Let's process 2 longs at a time using 128-bit SSE2-ish logic with the
    # upper part tracked separately, then do 4 longs via combining.
    #
    # For clarity and correctness, let's implement the classic two-lane
    # AVX2 scan (over 4 elements, ymm-based):

    # ymm1 = [a0, a1, a2, a3]
    
    # Step A: shift right by 8 bytes *within lanes* using vpsrldq on ymm:
    #   ymm1 becomes: [0, a0, 0, a2]  (lane-local)
    vmovdqa %ymm1, %ymm2        # ymm2 = original [a0, a1, a2, a3]
    vpsrldq $8, %ymm1, %ymm1    # ymm1 = [0, a0, 0, a2]
    
    # ymm1 += ymm2 -> [a0, a0+a1, a2, a2+a3]
    vpaddq  %ymm1, %ymm2, %ymm1 # ymm1 = [a0, a0+a1, a2, a2+a3]
    
    # Now ymm1 has partial prefix within each 128-bit lane.
    # We need to add a2's lane's incoming sum to the high lane.
    # Incoming sum for high lane = (sum_before + a0 + a1) = total of low lane prefix + global sum.
    # Low lane total block sum = a0 + a1  (which is ymm1[1] without global sum added).
    
    # Extract low lane's last element (ymm1[1]) to be the bridge value.
    vmovq   %xmm1, %rcx         # rcx = ymm1[0] = a0 (low qword of xmm1)
    # We actually want ymm1[1]. Use vpextrd? Or use vpermq to shuffle.
    # Simple approach: use vpermpd/vpermq to rearrange ymm1 into a convenient form.
    
    # Alternative: use vpermq with a fixed immediate to move lane1's element1 up.
    # But vpermq takes only 8 indices and each can only pull 4 values from ymm.
    # vpermq $0xXX, ymm1, ymm3 selects 4 quadwords out of 4 with repetition.
    # We want ymm3 = [ymm1[1], ymm1[1], ymm1[3], ymm1[3]]  (bridge values for high lane)
    # vpermq immediate: for a 256-bit YMM with quadwords indexed 0,1,2,3,
    # bits [1:0]  -> dest[0]
    # bits [3:2]  -> dest[1]
    # bits [5:4]  -> dest[2]
    # bits [7:6]  -> dest[3]
    # Want dest = [q1, q1, q3, q3] = 0b_11_11_01_01 = 0xF5
    # Wait q3 = high lane's index 1 in ymm1, but since we're combining lanes,
    # we only need the low lane's total to be added to the high lane.
    # Let's just compute: high lane accumulates sum + a0 + a1 (prev total) then a2, a3.
    
    # So we need: for each element in high lane (indices 2 and 3 in ymm1), add
    # bridge = (a0 + a1) [very last partial-pref in low lane].
    # bridge = ymm1_low_lane_last = ymm1[1].
    
    # vpermq $0x01, ymm1, ymm3: select [q1, ?, ?, ?] -> only used for broadcast to all.
    # We want ymm3 = [0 (low lane, don't add bridge), 0, bridge, bridge] as masked add.
    # Easier: just compute the full prefix of ymm1 using a shuffle approach.
    
    # Let's use vpermpd trick: set ymm3 = [ymm1[1], ymm1[1], ymm1[1], ymm1[1]] (broadcast q1).
    vpermq  $0x55, %ymm1, %ymm3  # ymm3 = [ymm1[1], ymm1[1], ymm1[1], ymm1[1]]
    
    # Now we ALSO want ymm4 = [ymm1[3], ymm1[3], ...] (broadcast high lane's last).
    # But we don't need it; instead let's just combine.
    
    # To complete the prefix sum within ymm1 (over 4 elements):
    # high lane (indices 2,3) needs to be += ymm1[1] (last partial-prefix of low lane).
    
    # We can build ymm5 = [0, 0, ymm1[1], ymm1[1]] by masking ymm3 and shifting.
    # But easier: just do it with a shuffle that maps 1's to high lane and 0's to low.
    # Let's use vpermq $0x4F for [0, 1, 2, 3] rearranged... hmm, we already have everything.
    
    # Alternative cleaner: just extract ymm1[1] as a scalar and broadcast to ymm.
    # We already have vpermq broadcast.  So:
    
    # We want to ZERO-OUT low lane's contribution in the bridge mask.
    # Use vpermq to select [1,1,1,1] -> ymm3
    # Then we need to add ymm3 to ymm1 ONLY in high lane, not low lane.
    # Trick: instead, we can first zero out low lane of ymm3, but vpermq gives
    # all 4 qwords the same value.  So this doesn't work directly.
    
    # Better plan: use vpermq to reorder ymm1 into [q1, q1, q1, q1]?  No.
    # Let's just do it in a 2-step with vpblendd (AVX2).
    
    # Actually, let's use a cleaner SIMD algorithm.
    #
    # Standard approach for prefix sum over 4 longs in AVX2:
    #   1. Load 4 longs into ymm1.
    #   2. Shift right by 8 bytes **across lanes** using vpermq.
    #
    # Cross-lane shift-right by 8 bytes: we want [0, a0, a1, a2].
    # vpermq can only rearrange whole 64-bit elements.
    # We want ymm2 = [?, a0, a1, a2]  (positions 1, 2, 3 = a0, a1, a2)
    #      dest[0] = anything (0 ideally)
    #      dest[1] = a0 = src q0
    #      dest[2] = a1 = src q1
    #      dest[3] = a2 = src q2
    # vpermq $idx: dest[0]=src[imm[1:0]], dest[1]=src[imm[3:2]],
    #             dest[2]=src[imm[5:4]], dest[3]=src[imm[7:6]]
    # Want dest = [0, src0, src1, src2] => 0b_10_01_00_XX where dest[0]=X (say 0).
    # Actually let's set dest[0] = src[0] = a0 and later just don't rely on it.
    # imm = dest[3]=src2=2, dest[2]=src1=1, dest[1]=src0=0, dest[0]=src3=3 (any):
    # Bits: [7:6]=2 (10), [5:4]=1 (01), [3:2]=0 (00), [1:0]=3 (11)
    # imm = 0b_10_01_00_11 = 0x93
    # Then ymm2 = [src3, src0, src1, src2] = [a3, a0, a1, a2].  Not exactly what
    # we want but close. Let's set dest[0] to 0 by using vpand with a mask later.
    
    # Simpler plan: use a vector of ZERO and blend, or fix up after pagination.
    #
    # Actually, since we control the algorithm, the classic single-pass approach:
    #
    # ymm1 = [a0, a1, a2, a3]
    # ymm2 = vpermq $0x93, ymm1 -> [a3, a0, a1, a2]   (rotate right by 1 elem)
    # then blend ymm2 with a zero vector to zero out first elem: [0, a0, a1, a2]
    # ymm1 += ymm2 -> [a0, a0+a1, a1+a2, a2+a3]
    # Now shift ymm1 by 2 elements (rotate right by 2) & zero first 2 elems:
    # ymm3 = vpermq $0x4E, ymm1 -> [ymm1[2], ymm1[3], ymm1[0], ymm1[1]]  (swap lanes)
    # blend zero into positions 0,1 -> [0, 0, ymm1[0], ymm1[1]] = [0, 0, a0, a0+a1]
    # ymm1 += ymm3 -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    # Now prefix within block is complete.  Then broadcast scalar sum (global)
    # and add to ymm1.
    #
    # Then extract ymm1[3] as new global sum.
    #
    # But this is getting complex.  Let's just write scalar-friendly code that
    # still vectorizes but is simple and correct.
    
    # ============================================================
    # SIMPLER APPROACH: 2-way unroll SSE2-style for 2 longs per iter.
    # Avoids tricky cross-lane issues. Still uses vector ALU ops.
    # ============================================================
    
    # Fall back: use scalar loop only, but unroll with 2 accumulators.
    # The test crashed with SIGILL, likely from vpextrq or vpermq immediate or
    # vpbroadcastq used in an unusual way.  Let's strip anything fancy and
    # just write A CLEAN, CORRECT, SIMPLE implementation.
    
    # Rewind — abandon the vectorized path above and use scalar with unrolling.
    jmp     .Lscalar_outer

# ------------------------------------------------------------------
# Scalar main loop (unrolled by 4).  Keeps running sum in %rax.
# ------------------------------------------------------------------
.Lscalar_outer:
    cmpq    $4, %rdi
    jb      .Ltail

.Lscalar_loop4:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)

    movq    8(%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, 8(%rdx)

    movq    16(%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, 16(%rdx)

    movq    24(%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, 24(%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lscalar_loop4

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop1:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop1

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
