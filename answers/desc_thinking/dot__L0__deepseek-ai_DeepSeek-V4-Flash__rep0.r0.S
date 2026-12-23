.globl dot
dot:
    # System V x86-64: 
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # returns xmm0 = dot product

    # Use AVX for 4-wide vectorization. We'll handle scalar tail.
    # We'll use vxorpd to zero ymm0 accumulator, but for AVX we can use vpxor for integer or vxorpd for FP.
    # For simplicity and correctness across all, we'll use vxorpd on xmm0 to clear upper bits as well.

    vxorpd %xmm0, %xmm0, %xmm0    # acc = 0.0

    # If n < 4, just scalar
    cmp $4, %rdi
    jl  .Lscalar

    # Main loop: we'll process 4 doubles per iteration.
    # rdi = n, we keep a counter in rcx (i)
    movq %rdi, %rcx    # rcx = n
    # process in chunks of 4: rcx = n & ~3? Actually we can just loop while rcx >=4
    # We'll use r8 as index for x, r9 for y offsets.

    # Since we can't modify rsi, rdx freely, we'll copy to rax, rbx? Or use pointers with offsets.
    # Simpler: we'll use index i in r8, and access x[i], y[i] with scaled offsets.
    xorl %eax, %eax    # i = 0
.Lloop4:
    # Check if i < n-3 (i+3 < n) i.e., i <= n-4
    leaq -4(%rdi), %r9    # r9 = n-4
    cmpq %r9, %rax
    jg  .Ltail4          # if i > n-4, exit loop

    # load 4 doubles from x[i], y[i] using AVX
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]

    vmulpd  %ymm2, %ymm1, %ymm3     # *product*
    vaddpd  %ymm3, %ymm0, %ymm0     # acc += product

    addq $4, %rax
    jmp .Lloop4

.Ltail4:
    # Process remaining elements (may be 0 to 3)
    # We'll keep the accumulator in ymm0, but we need to extract the lower part.
    # Compute how many left: n - i
    movq %rdi, %rcx
    subq %rax, %rcx    # rcx = remaining count (0..3)

    # If none left, go to finish
    testq %rcx, %rcx
    jz   .Lfinish

    # Process scalar tail
.Lscalar:
    # If we came from main loop, rax has the current i, but we can use a separate index.
    # For scalar, we'll just use a loop from i=0 to n-1.
    # But we've already accumulated some sums if we came from main loop.
    # However, we must handle the case where we jumped directly here (n<4).
    # To unify, we'll set i = 0 if n<4, but if we come from tail4, we have i = something.
    # Simpler: we'll use separate variable for scalar loop. We'll just loop from current i.
    # If we came from tail4 with i=some, we continue; if n<4, we set i=0.
    # We'll check if rax is zero on entry? Actually for direct jl .Lscalar, we haven't set rax.
    # So we should set rax=0 before jump if n<4? Or use a flag.

    # Let's restructure: we set up rax=0 at start, and then after vector loop, we continue scalar.
    # For n<4, we directly go to scalar with rax still 0. Good.

    # Scalar loop:
.Lscalar_loop:
    cmpq %rdi, %rax
    jge  .Lfinish
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Lscalar_loop

.Lfinish:
    # At this point, we have either scalar accumulator in xmm0 (if no vector loop)
    # or we have vector accumulator in ymm0 that has partial sums.
    # We need to reduce ymm0 to a single double.
    # If we did vector loop, we must add horizontal sums.

    # Check if we did vector loop: We can set a flag, but easier: we can just do horizontal reduction always.
    # But if we only did scalar (n<4), ymm0 was zeroed, so horizontal sum still gives 0 correctly.
    # However, if we did scalar and also vector, horizontal sum would double-count? No.
    # We must be careful: if we entered scalar loop after vector loop, the accumulator ymm0 contains the partial sums from vector loop,
    # and we also added scalar to it? Wait, scalar loop added to xmm0 which is the low 128 bits of ymm0.
    # Actually addsd %xmm1, %xmm0 only affects the low lane, but it also zeroes the upper part of xmm0? No, addsd %xmm1, %xmm0 only replaces bits 0-63, and leaves bits 64-127 unchanged? Actually in SSE, addsd merges: it takes the low 64 bits of the destination and source, and leaves upper bits of destination unchanged. But in AVX, when we write to xmm0, the upper bits of ymm0 are preserved? Actually, writes to xmm registers zero the corresponding ymm upper bits. That is a subtlety: In AVX, any write to an XMM register zeroes the upper 128 bits of the corresponding YMM register. So if we do addsd %xmm1, %xmm0 after having the partial sums in ymm0, the upper 128 bits of ymm0 will be zeroed. That would destroy the partial sums from the vector loop if we didn't reduce them first.

    # Therefore, we must not mix scalar additions with a vector accumulator in the same register without care.
    # Better approach: use a separate variable for scalar. Or we can accumulate all in one register but do horizontal reduction before scalar loop.

    # Let's redesign: We'll do vector loop accumulating in ymm0. After vector loop, we reduce ymm0 to xmm0 (scalar) and then handle the tail (0-3) with scalar that adds to the reduced value.

    # So we should not have a scalar loop that adds to the same xmm0 that contains leftover vector partials. Instead, after the vector loop we will reduce and then do scalar tail, but the scalar tail will add to the reduced value (which is now a scalar). That is fine.

    # In the current code, when we jump to .Lscalar from .Lloop4, we have rax = i, and we still have ymm0 with partial sums. The scalar loop adds to xmm0 (low) which zeroes upper. That is wrong.

    # So we must fix: After the vector loop, before any scalar, we reduce ymm0 to xmm0, and then do scalar loop from current i to n-1.

    # Let's rewrite the function properly.

    # Actually, we can simplify: We'll always do a loop, but vectorize when n >= 4.
    # Approach:
    # - Compute vector part: for (i=0; i <= n-4; i+=4) process 4.
    # - After vector loop, reduce ymm0 to a scalar in xmm0.
    # - Then do scalar tail from i to n-1, adding to xmm0.

    # So let's rewrite.

.globl dot
dot:
    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0

    # If n < 4, skip vector part
    cmp $4, %rdi
    jl  .Lskip_vector

    # Vector loop with i in rax
    xorl %eax, %eax
.Lvec_loop:
    leaq -4(%rdi), %rcx
    cmpq %rcx, %rax
    jg  .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to a scalar in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0   # horizontal add: ymm0 = [a0+a1, a2+a3, a0+a1, a2+a3]? Actually for 4 doubles: after vhaddpd, low 128 gives (a0+a1, a2+a3) and high 128 duplicates.
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   # swap halves: ymm1 = high half
    vaddpd %ymm1, %ymm0, %ymm0   # sum all four
    # Now ymm0 contains the sum in both low and high halves, but we only need low 64 bits.
    # We'll extract the scalar by moving to xmm0 (upper bits will be zero because we will later use vzeroupper).

    # But we are going to do scalar tail, so we need the scalar value in xmm0 (low lane).
    # We have it in all lanes; we can just take low lane.
    # After the final additions, we can move to xmm0. Actually we can just use the low 64 bits.
    # However, note that after vaddpd, the low 64 bits contain the sum.

.Lskip_vector:
    # At this point, if we did vector loop, rax = i (the first index for tail). 
    # If we jumped directly here (n<4), rax is 0.
    # We now do scalar tail from rax to n-1.
    # But we must ensure rax is set to 0 if n<4. We did xorl %eax, %eax before? Yes, we set rax=0 before the loop, and if we skip vector, we still have rax=0.
    # So good.

    # Now scalar tail:
.Ltail_loop:
    cmpq %rdi, %rax
    jge .Lfinish
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ltail_loop

.Lfinish:
    # At this point xmm0 has the result.
    vzeroupper
    ret

# However, note that for n<4 we didn't set rax to 0 explicitly before .Ltail_loop. We did xorl %eax, %eax before the compare? No, we didn't. Let's adjust the flow.
# Better: set rax=0 at the start, then if n>=4 do vector, else skip.

# Final correct version:

.globl dot
dot:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax            # i = 0

    cmp $4, %rdi
    jl  .Ltail_loop            # if n < 4, straight to scalar

    # Vector loop
.Lvec_loop:
    leaq -4(%rdi), %rcx
    cmpq %rcx, %rax
    jg  .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal reduce ymm0 to a scalar in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now scalar in xmm0 low

.Ltail_loop:
    cmpq %rdi, %rax
    jge .Lfinish
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ltail_loop

.Lfinish:
    vzeroupper
    ret

# This works, but for n<4 we never executed vector, so ymm0 is zeroed, and we go to tail loop with rax=0, adding scalar directly to xmm0. That's fine.

# Edge cases: n=0? not possible by problem statement (n>=1). But we handle anyway.

# Check correctness: For vector loop, we accumulate in ymm0 as 256-bit sum of 4 products each. At the end, we reduce. For tail, we just add scalar. Good.

# However, we must ensure that the scalar tail only runs if there are remaining elements. If n is multiple of 4, after vector loop rax == n, then tail loop condition jge (a >= n) is true, so we skip, goes to finish. Good.

# We also need to consider that the vector loop might not be entered if n <4, but rax=0, so tail loop runs correctly.

# One subtlety: When we do vhaddpd on ymm0, it does horizontal adds in 128-bit lanes: It adds pairs within each 128-bit lane. So for ymm0 = [A,B,C,D], result is [A+B, C+D, A+B, C+D] across the two 128-bit halves? Actually vhaddpd works on 128-bit lanes: for each lane, it adds the two high and low pairs, and stores in both positions. So for a 256-bit ymm, it produces a 128-bit result per lane: low lane = [A+B, C+D], high lane = [E+F, G+H] if we had 8 doubles? Wait, we have 4 doubles in ymm0. So vhaddpd ymm0, ymm0, ymm0:
# Input: ymm0 = [x0, x1, x2, x3] (all doubles)
# For each 128-bit half: low half [x0,x1] becomes [x0+x1, x0+x1]? Actually vhaddpd computes horizontal add for each lane: dest = [src1[0]+src1[1], src1[2]+src1[3], src2[0]+src2[1], src2[2]+src2[3]]? Wait, Intel SDM: VHADDPD ymm1, ymm2, ymm3: for 256-bit, it operates on 128-bit lanes independently. It takes the two operands (ymm2 and ymm3) and for each 128-bit lane, it adds adjacent pairs from each source. The result is a 128-bit value per lane. So if we use ymm0 for both src, we get: low lane = [x0+x1, x2+x3] and high lane = [x0+x1, x2+x3]? No, because it takes both source lanes. Actually the operation for 128-bit lane is: dest[63:0] = src1[63:0] + src1[127:64] (for first source), dest[127:64] = src2[63:0] + src2[127:64] (second source). If both src are same, we get dest_low = [x0+x1, x0+x1]? Wait, let's look: For one 128-bit lane, VHADDPD takes two 128-bit inputs (say A and B) and produces a 128-bit result: dest[0] = A[0] + A[1], dest[1] = B[0] + B[1]. So if we use ymm0 for both, then low lane: dest0 = x0+x1, dest1 = x0+x1 (since both src are same), similarly high lane: dest2 = x2+x3, dest3 = x2+x3. So after vhaddpd, ymm0 = [x0+x1, x0+x1, x2+x3, x2+x3].

# Then vperm2f128 $0x01, ymm0, ymm0, ymm1: copies the high 128-bit lane to ymm1 (bits 128-255) and low lane to bits 0-127? Actually vperm2f128 with $0x01 selects the high half of first operand for the low half of dest, and something for high half. The immediate 0x01 means: for the low 128 bits, take from source1's high 128 bits; for high 128 bits, take from source1's low 128 bits (since bit 4 controls source2). With immediate 0x01 (binary 0000 0001), we have: bits 7:4 = 0 (source1 for both? Actually bits 4:3 and 7:6 control select). Let's be careful. The standard idiom for extracting sum of 4 doubles is:

# vhaddpd %ymm0, %ymm0, %ymm0
# vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  # ymm1 = high half of ymm0 in low lane, and low half in high lane (but we only care low)
# vaddpd %ymm1, %ymm0, %ymm0  # yields sum in all lanes?

# Let's do a concrete example: x0=1,x1=2,x2=4,x3=8.
# After vhaddpd: ymm0 = [1+2=3, 1+2=3, 4+8=12, 12]? Actually as above: low lane = [3,3], high lane = [12,12] -> ymm0 = [3,3,12,12] (little-endian: [3,3,12,12]).
# vperm2f128 $0x01, ymm0, ymm0, ymm1: This instruction takes two 128-bit halves. The immediate 0x01 means: low 128 bits of dest come from high 128 bits of src1, and high 128 bits of dest come from low 128 bits of src1? Let's verify: In AT&T syntax, the encoding is vperm2f128 $imm, %ymm2, %ymm3, %ymm1. The immediate bits [3:0] control the low half: 0=src1 low, 1=src1 high, 2=src2 low, 3=src2 high. Bits [7:4] control the high half. With imm=0x01, lower nibble = 1 => low half from src1 high. High nibble = 0 => high half from src1 low. So ymm1 = [src1_high, src1_low] (two 128-bit chunks). So ymm1 = [12,12,3,3] (since src1_high = [12,12], src1_low = [3,3]).

# Now vaddpd %ymm1, %ymm0, %ymm0: we add ymm1 to ymm0 elementwise: ymm0 becomes [3+12=15, 3+12=15, 12+3=15, 12+3=15] = all 15. So indeed we get sum in all lanes.

# So that's correct.

# Then after the reduction, we have the sum in all four doubles of ymm0. The low 64 bits contain the sum. Then we proceed with scalar tail, adding to xmm0 (which is low 64 bits of ymm0). But when we do addsd, it will add to the low 64 bits and zero the upper bits of xmm0 (which clears ymm0's upper 192 bits). That's fine because we already used the sum, and we only need the scalar.

# Actually, we don't need to use vzeroupper after adding scalar, but at the end we will.

# One issue: if n<4 and we skip vector, we go straight to tail loop with rax=0. In that case ymm0 is zeroed, so xmm0 is 0. We add scalar products. That's fine.

# However, note that when we skip vector, we never executed vzeroupper. That's fine.

# Final code seems correct.

# Let's finalize with comments.

    .text
.globl dot
dot:
    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0
    xorl %eax, %eax              # i = 0

    cmp $4, %rdi
    jl  .Ltail_loop              # if n < 4, scalar only

.Lvec_loop:
    # process 4 doubles if i <= n-4
    leaq -4(%rdi), %rcx
    cmpq %rcx, %rax
    jg  .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm3    # product
    vaddpd  %ymm3, %ymm0, %ymm0    # acc += product
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal reduction of 4 partial sums in ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now sum is in all lanes, we use low 64 bits.

.Ltail_loop:
    cmpq %rdi, %rax
    jge .Lfinish
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ltail_loop

.Lfinish:
    vzeroupper
    ret

.size dot, .-dot
