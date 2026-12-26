# x86-64 Linux, System V calling convention
# void sort8(long n, long *a)
# rdi = n, rsi = a
# Sorts each consecutive group of 8 64-bit signed integers in place.
# Uses AVX2 for branchless sorting network.

    .text
    .globl sort8
    .p2align 4

sort8:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = pointer to current block

    # Number of 8-element groups
    shrq    $3, %rbx
    testq   %rbx, %rbx
    jz      .Ldone

    # Use r13 as loop counter (number of groups remaining)
    movq    %rbx, %r13

.Lloop:
    # Load 8 x 64-bit integers from r12 into ymm0
    vmovdqu 0(%r12), %ymm0

    # =====================
    # 8-element sorting network
    # We need to sort 8 lanes in ymm0.
    # We will use a sequence of compare-and-swap operations.
    # For each pair (i, j) with i < j:
    #   We want ymm0[i] = min(ymm0[i], ymm0[j])
    #   We want ymm0[j] = max(ymm0[i], ymm0[j])
    #
    # Strategy using AVX2:
    # 1. Create a permuted copy of ymm0 where lanes i and j are swapped: ymm_t
    # 2. ymm_a = vpminsq(ymm0, ymm_t)  -> ymm_a[i]=min, ymm_a[j]=min, others=original
    # 3. ymm_b = vpmaxsq(ymm0, ymm_t)  -> ymm_b[i]=max, ymm_b[j]=max, others=original
    # 4. We need to put min back at i and max back at j.
    #    For k not in {i,j}, ymm0[k] is unchanged.
    #    For lane i: we want ymm_a[i] (which is min)
    #    For lane j: we want ymm_b[j] (which is max)
    #    
    #    We can construct the result by blending or permuting.
    #    Let's try a simpler approach: since we only change two lanes, 
    #    we can use vpermq to bring the correct values to the right place?
    #    No, vpermq is a global permutation.
    #
    #    Alternative: Use vblendmpq or vblendmpd? No, we need 64-bit blend.
    #    vblendmpq is not in AVX2? Wait, VPMASKMOV or VBLENDMP?
    #    Actually, AVX2 has VPBLENDMQ? No, it's VBLENDMPD (double precision)?
    #    Wait, for integers, we have VPBLENDMB/Q?
    #    Let's check: AVX2 integer blend instructions: VPBLENDMB (8-bit), VPBLENDMD (32-bit).
    #    There is no 64-bit integer blend in AVX2.
    #
    #    So we must use a different method to combine.
    #    Since i and j are specific, we can:
    #    1. Save ymm0.
    #    2. Permute ymm0 to swap i and j -> ymm_swap
    #    3. ymm_min = vpminsq(ymm0, ymm_swap)
    #    4. ymm_max = vpmaxsq(ymm0, ymm_swap)
    #    5. Now, ymm_min has min at i and j. ymm_max has max at i and j.
    #    6. We need a mask that selects ymm_min at i, ymm_max at j, and ymm0 elsewhere.
    #       This is tricky without a 64-bit blend.
    #
    #    Let's try a different permutation trick.
    #    We can create a vector where:
    #    lane i contains ymm_min[i]
    #    lane j contains ymm_max[j]
    #    Other lanes contain original ymm0 values.
    #
    #    Is there a way to do this with vpermq?
    #    If we create a vector V_min where all lanes are ymm_min? No.
    #
    #    Let's use a scalar-like approach but with vectors for the compare?
    #    Actually, the simplest robust way in AVX2 for 64-bit integers is to use
    #    vpminsq/vpmaxsq and then fix up the positions.
    #
    #    Wait, I can just do:
    #    ymm_res = ymm0
    #    ymm_t = perm(ymm0, swap i,j)
    #    ymm_min = min(ymm0, ymm_t)
    #    ymm_max = max(ymm0, ymm_t)
    #    
    #    Now, notice:
    #    ymm_min[i] = min(a_i, a_j)
    #    ymm_min[j] = min(a_j, a_i) = min(a_i, a_j)
    #    ymm_max[i] = max(a_i, a_j)
    #    ymm_max[j] = max(a_j, a_i) = max(a_i, a_j)
    #    
    #    We want result[i] = ymm_min[i] and result[j] = ymm_max[j].
    #    
    #    We can compute a new vector ymm_c where:
    #    ymm_c[i] = ymm_min[i]
    #    ymm_c[j] = ymm_max[j]
    #    ymm_c[k] = ymm0[k] for k != i,j
    #
    #    How to build ymm_c?
    #    We can use vpermq to extract ymm_min[i] and ymm_max[j]?
    #    vpermq works on 32-bit lanes? No, vpshufq works on 64-bit?
    #    Wait, VPshufq is for 64-bit integers in YMM?
    #    Intel manual: VPshufq: SHUFFLE Packed 64-bit Integers.
    #    Yes! VPshufq shuffles 64-bit elements in YMM registers.
    #    
    #    So:
    #    ymm_min[i] is available.
    #    ymm_max[j] is available.
    #    
    #    We can create a vector ymm_val_min where all lanes are ymm_min? No.
    #    We need to pick specific lanes.
    #    
    #    Let's create:
    #    ymm_pick_min = vpshufq(ymm_min, const_pick_i) -> puts ymm_min[i] in all lanes? No, vpshufq picks one source lane for each destination lane.
    #    If we want ymm_min[i] in lane i, and ymm_min[j] in lane j?
    #    
    #    Actually, we don't need all lanes to be that value. We just need to combine.
    #    
    #    Let's try this:
    #    1. ymm_t = vpshufq(ymm0, IMM_swap_ij)  # swaps i and j in ymm0
    #    2. ymm_min = vpminsq(ymm0, ymm_t)
    #    3. ymm_max = vpmaxsq(ymm0, ymm_t)
    #    
    #    Now, consider the vector ymm_min. It has min value at i and j.
    #    Consider the vector ymm_max. It has max value at i and j.
    #    
    #    We want to put min at i and max at j.
    #    
    #    We can create a vector ymm_mask_bits? No.
    #    
    #    Let's use vblendmp? No 64-bit integer blend.
    #    
    #    What if we do:
    #    ymm_res = ymm_min  # Start with mins
    #    Then we need to overwrite lane j with ymm_max[j].
    #    We also need to restore lanes k != i,j to ymm0[k]. But ymm_min[k] = ymm0[k] for k != i,j.
    #    So ymm_min is correct for all lanes EXCEPT lane j (which has min instead of max) and lane i is correct (min).
    #    Wait:
    #    Lane i: ymm_min[i] = min. Correct.
    #    Lane j: ymm_min[j] = min. We want max.
    #    Lane k: ymm_min[k] = ymm0[k]. Correct.
    #    
    #    So we just need to fix lane j!
    #    We need to put ymm_max[j] into lane j of ymm_min.
    #    
    #    How to do that?
    #    We can use vpshufq to move ymm_max[j] to lane j?
    #    If we create a vector where lane j is ymm_max[j], and other lanes are garbage, and then blend?
    #    But we don't have a blend.
    #    
    #    However, we can use vpshufq to place ymm_max[j] into all lanes? No.
    #    We can create ymm_fix = vpshufq(ymm_max, IMM_j_to_j) ?
    #    IMM_j_to_j would put ymm_max[j] into lane j, and other lanes would be... whatever the immediate says.
    #    If we set the immediate such that lane j picks from j, and other lanes pick from themselves in ymm_max?
    #    Then ymm_fix = ymm_max (identity perm). That doesn't help.
    #    
    #    We need to insert one value into one lane.
    #    We can use vinsertf128? No, that's 128-bit.
    #    We can use vinserti128? 128-bit.
    #    For 64-bit lanes, we can use vextracti128 + vinserti128 + vpermq?
    #    That is very complex.
    #
    #    Let's look at the scalar solution again. It was crashing with SIGSEGV.
    #    Why?
    #    Maybe the stack alignment? No.
    #    Maybe the registers?
    #    In the scalar version, I used rax, rdx, r8, r9, r10, r11, r13, r14.
    #    r13 was used as the loop counter AND as a[6].
    #    AH! THAT'S THE BUG!
    #    In the scalar version, I did:
    #    movq %rbx, %r13  # r13 = count
    #    ...
    #    movq 48(%r12), %r13  # a[6] -> r13
    #    This OVERWRITES the loop counter r13!
    #    Then `decq %r13` decrements a[6]'s value, not the count.
    #    Then `jnz .Lloop` uses the corrupted counter.
    #    This leads to infinite loops or out-of-bounds access -> SIGSEGV.
    #
    #    Okay, the scalar logic was flawed due to register conflict.
    #    I can fix the scalar version by using a different register for the loop counter, or saving/restoring a[6] in a register that doesn't conflict.
    #    I used r15 for something? No, r15 was pushed but not used in the scalar code snippet.
    #    I used rbx for n (divided by 8).
    #    I used r12 for pointer.
    #    I used r13 for counter.
    #    I used r14 for a[7].
    #    I used rax, rdx, r8, r9, r10, r11 for a[0..5].
    #    I used r13 for a[6]. CONFLICT.
    #
    #    Fix: Use r15 for a[6]? Or use rcx?
    #    Caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-r11.
    #    I can use rcx for the loop counter?
    #    If I use rcx for the counter, I don't need to save it.
    #    Let's restart the scalar approach with correct registers.
    #
    #    Plan B (Scalar):
    #    r12 = pointer
    #    rcx = count (caller-saved, ok to clobber)
    #    rax = a[0]
    #    rdx = a[1]
    #    r8  = a[2]
    #    r9  = a[3]
    #    r10 = a[4]
    #    r11 = a[5]
    #    r13 = a[6]
    #    r14 = a[7]
    #    
    #    This works! rcx is free.
    #
    #    Let's re-implement the scalar sorting network carefully.

    # Clear vector registers to be safe? Not strictly necessary if we only use GPRs.
    # But we loaded into ymm0 earlier? No, in this plan we skip vector load.
    # Let's just use GPRs.

    # We are in .Lloop
    # r12 points to current block
    # rcx is count of remaining blocks? 
    # Wait, in the previous code I used r13 as count. Let's use rcx.
    # Initialize rcx properly in the prologue.

    # Let's rewrite the whole function with the Scalar Plan B.

# ... (I will write the full code below) ...

    # Reload the structure
    # For now, let's just exit this broken path and write the correct one.
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# --- Correct Implementation ---

    .text
    .globl sort8
    .p2align 4

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   # dummy, r14 is not saved yet? 
    # Let's save all callee-saved we might use: rbx, r12, r13, r14, r15
    # I used r14 in the previous attempt for a[7].
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = a

    shrq    $3, %rbx        # rbx = n / 8
    testq   %rbx, %rbx
    jz      .Lend

    movq    %rbx, %rcx      # rcx = loop counter

.Lloop:
    # Load 8 elements
    movq    0(%r12),  %rax  # a[0]
    movq    8(%r12),  %rdx  # a[1]
    movq    16(%r12), %r8   # a[2]
    movq    24(%r12), %r9   # a[3]
    movq    32(%r12), %r10  # a[4]
    movq    40(%r12), %r11  # a[5]
    movq    48(%r12), %r13  # a[6]
    movq    56(%r12), %r14  # a[7]

    # Sorting Network (24 comparators)
    # Each comparator (i, j):
    #   cmpq reg_i, reg_j
    #   cmovg reg_j, reg_i   # if reg_i < reg_j (i.e. reg_j > reg_i), move reg_j to reg_i? 
    #   Wait. 
    #   We want reg_i = min, reg_j = max.
    #   If reg_i < reg_j, then reg_i is already min, reg_j is max. No swap.
    #   If reg_i > reg_j, then we need to swap.
    #   cmpq reg_j, reg_i
    #   cmovg reg_i, reg_j   # If reg_i > reg_j (reg_j < reg_i? No. cmp subtracts src from dst? No. cmp src, dst means dst - src? 
    #   Let's check AT&T syntax: cmp src, dst
    #   It sets flags based on dst - src.
    #   cmovg moves if dst > src.
    #   
    #   So:
    #   cmpq %reg_j, %reg_i  # reg_i - reg_j
    #   cmovg %reg_j, %reg_i # If reg_i > reg_j, move reg_j to reg_i. Now reg_i has the smaller value.
    #   cmovl %reg_i, %reg_j # If reg_i < reg_j (from the previous state? No, flags are from the cmp).
    #   Wait, cmovl uses the same flags.
    #   If reg_i > reg_j, then reg_i - reg_j > 0, so GF=1. cmovg executes.
    #   If reg_i < reg_j, then reg_i - reg_j < 0, so LF=1. cmovl executes.
    #   
    #   Sequence:
    #   cmpq  %reg_j, %reg_i   # flags = reg_i - reg_j
    #   cmovg %reg_j, %reg_i   # if reg_i > reg_j, reg_i becomes reg_j (min)
    #   cmovl %reg_i, %reg_j   # if reg_i < reg_j, reg_j becomes reg_i (min)
    #   Note: If reg_i > reg_j, cmovg sets reg_i to old_reg_j. 
    #         Then cmovl checks if reg_i < reg_j. 
    #         New reg_i = old_reg_j. Old reg_j = old_reg_j.
    #         Is old_reg_j < old_reg_j? No.
    #         So cmovl does NOT execute.
    #         So reg_j remains old_reg_j (max).
    #         Result: reg_i = min, reg_j = max. Correct.
    #
    #   If reg_i < reg_j:
    #   cmovg does not execute. reg_i remains old_reg_i (min).
    #   cmovl executes (reg_i < reg_j). reg_j becomes old_reg_i (min).
    #   Wait. If reg_j becomes old_reg_i, then reg_j = min.
    #   But we want reg_j = max.
    #   So this logic is wrong for the second half.
    #
    #   Let's trace:
    #   Goal: i=min, j=max.
    #   Case 1: i > j.
    #     Swap them.
    #   Case 2: i < j.
    #     Do nothing.
    #   Case 3: i == j.
    #     Do nothing.
    #
    #   Standard swap if i > j:
    #   cmpq  %reg_j, %reg_i   # i - j
    #   cmovg %reg_j, %reg_i   # if i > j, i = j
    #   cmovg %reg_i, %reg_j   # if i > j (ORIG), j = i (ORIG)
    #   But the flags are from the first cmp.
    #   If i > j, first cmovg changes i to j.
    #   Second cmovg checks if i > j (still true from flags).
    #   So j becomes i (which is now j). So j = j. No change to j.
    #   This only swaps i, not j.
    #
    #   Correct swap pattern:
    #   cmpq  %reg_j, %reg_i
    #   cmovg %reg_j, %reg_i   # i = min(i, j)
    #   # Now we need j = max(i, j).
    #   # The max is the other one.
    #   # If we did i = j (because i>j), then j should be old i.
    #   # If we did nothing (i<j), then j should be old j (which is max).
    #   # This is hard to do with cmovg/l on the same flags.
    #
    #   Alternative:
    #   cmpq  %reg_i, %reg_j   # j - i
    #   cmovg %reg_i, %reg_j   # if j > i, j = i? No.
    #
    #   Let's use a simpler 3-instruction sequence or just use min/max logic.
    #   Actually, the standard idiom is:
    #   min_i_j = min(i, j)
    #   max_i_j = max(i, j)
    #
    #   We can use:
    #   cmpq  %reg_j, %reg_i   # i - j
    #   movq  %reg_i, %tmp    # save i
    #   cmovl %reg_j, %reg_i  # if i < j, i = j
    #   cmovg %tmp, %reg_j    # if i > j (orig), j = i (orig)
    #   But we don't have a tmp register for every comparator without spilling.
    #
    #   Wait, we have 8 values in 8 registers.
    #   We can use a 4th operand? No, x86 is 3-address.
    #
    #   Let's use the fact that if we swap, we can just exchange.
    #   cmpq  %reg_j, %reg_i
    #   jle   .Lskip_swap
    #   movq  %reg_i, %reg_j
    #   movq  %reg_j, %reg_i  # WRONG! reg_j was just changed.
    #   movq  %reg_i, %reg_j  # Need temp.
    #
    #   Okay, let's use a scratch register for the swap.
    #   We have r15 free? 
    #   In the prologue, I saved r15.
    #   So I can use r15 as a temporary.
    #
    #   Comparator (i, j):
    #   cmpq  %reg_j, %reg_i
    #   jle   .Lskip
    #   movq  %reg_i, %r15
    #   movq  %reg_j, %reg_i
    #   movq  %r15,  %reg_j
    # .Lskip:
    #
    #   This uses a jump. Branches might be unpredictable but for a small fixed network it's okay.
    #   Or, branchless:
    #   cmpq  %reg_j, %reg_i   # i - j
    #   cmovg %reg_i, %r15     # if i > j, r15 = i
    #   cmovg %reg_j, %reg_i   # if i > j, i = j
    #   cmovg %r15,  %reg_j   # if i > j (orig flags), j = r15 (which is i_orig)
    #   
    #   Let's verify branchless:
    #   If i > j:
    #   Flags: i > j.
    #   cmovg r15, i  -> r15 = i
    #   cmovg i, j    -> i = j
    #   cmovg j, r15  -> j = i_orig
    #   Result: i = j_orig, j = i_orig. Swapped. Correct.
    #
    #   If i <= j:
    #   Flags: i <= j (not >).
    #   cmovg r15, i  -> r15 unchanged
    #   cmovg i, j    -> i unchanged
    #   cmovg j, r15  -> j unchanged
    #   Result: Unchanged. Correct.
    #
    #   This works! 4 instructions per comparator (cmp + 3 cmov).
    #   Total 24 comparators * 4 = 96 instructions. Very fast.

    # Macro-like definition for comparator
    # CMP(i_reg, j_reg)
    
#define CMP(i, j) \
    cmpq  j, i \
    cmovg i, %r15 \
    cmovg j, i \
    cmovg %r15, j

    # Round 1: (0,1), (2,3), (4,5), (6,7)
    CMP(%rax, %rdx)
    CMP(%r8,  %r9)
    CMP(%r10, %r11)
    CMP(%r13, %r14)

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    CMP(%rax, %r8)
    CMP(%rdx, %r9)
    CMP(%r10, %r13)
    CMP(%r11, %r14)

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    CMP(%rax, %r10)
    CMP(%rdx, %r11)
    CMP(%r8,  %r13)
    CMP(%r9,  %r14)

    # Round 4: (1,3), (5,7)
    CMP(%rdx, %r9)
    CMP(%r11, %r14)

    # Round 5: (0,2), (4,6)
    CMP(%rax, %r8)
    CMP(%r10, %r13)

    # Round 6: (0,1), (2,3), (4,5), (6,7)
    CMP(%rax, %rdx)
    CMP(%r8,  %r9)
    CMP(%r10, %r11)
    CMP(%r13, %r14)

    # Round 7: (1,5), (3,7)
    CMP(%rdx, %r11)
    CMP(%r9,  %r14)

    # Round 8: (1,3), (5,7)
    CMP(%rdx, %r9)
    CMP(%r11, %r14)

    # Store back
    movq    %rax,  0(%r12)
    movq    %rdx,  8(%r12)
    movq    %r8,   16(%r12)
    movq    %r9,   24(%r12)
    movq    %r10,  32(%r12)
    movq    %r11,  40(%r12)
    movq    %r13,  48(%r12)
    movq    %r14,  56(%r12)

    # Next block
    addq    $64, %r12
    decq    %rcx
    jnz     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
