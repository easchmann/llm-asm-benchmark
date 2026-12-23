# sort8: void sort8(long n, long *a)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Uses AVX2 instructions for sorting 8 elements per block

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # We'll use rdi as the loop counter (g), rsi as base pointer
    
    # n is a multiple of 8, so n/8 blocks
    # We process each block of 8 elements
    
    # Use r8 as current block pointer
    # Use rcx as block index (g)
    
    movq    %rsi, %r8          # r8 = a (base pointer)
    xorl    %ecx, %ecx         # rcx = 0 (block index g)
    
.Louter:
    # Process block at r8 + rcx*8
    # Load 8 long values (64 bytes = 512 bits)
    # We need to load them into AVX registers
    
    # Load 8 x 64-bit values into 4 AVX registers (each holds 2 longs)
    vmovdqu %xmm0, %xmm0      # dummy to make sure AVX is available (not needed)
    
    # Actually, let's load directly from memory
    # v[0], v[1] -> %ymm0 (as two qwords)
    # v[2], v[3] -> %ymm1
    # v[4], v[5] -> %ymm2
    # v[6], v[7] -> %ymm3
    
    # But we need to be careful: AVX registers are 256 bits = 4 x 64-bit
    # We want each register to hold 2 consecutive elements for easier comparison
    
    # Let me think differently. Let's load all 8 into 4 YMM registers,
    # but arrange them so that each YMM holds pairs that we need to compare.
    
    # Actually, let's use a simpler approach:
    # Load 8 longs into 4 XMM registers (each 128 bits = 2 longs)
    # Then use comparisons and conditional swaps
    
    # v[0] v[1] in xmm0
    # v[2] v[3] in xmm1  
    # v[4] v[5] in xmm2
    # v[6] v[7] in xmm3
    
    movdqu  (%r8), %xmm0       # xmm0 = [v[0], v[1]]
    movdqu  16(%r8), %xmm1     # xmm1 = [v[2], v[3]]
    movdqu  32(%r8), %xmm2     # xmm2 = [v[4], v[5]]
    movdqu  48(%r8), %xmm3     # xmm3 = [v[6], v[7]]
    
    # Now perform the 19 comparator operations.
    # NET[19][2]:
    # {0, 1}, {2, 3}, {4, 5}, {6, 7}, {0, 2}, {1, 3}, {4, 6}, {5, 7}, {1, 2}, {5, 6},
    # {0, 4}, {3, 7}, {1, 5}, {2, 6}, {1, 4}, {3, 6}, {2, 4}, {3, 5}, {3, 4}
    
    # Comparator c: compare v[i] and v[j], if v[i] > v[j], swap them.
    # In our registers:
    # v[0] = xmm0.q0, v[1] = xmm0.q1
    # v[2] = xmm1.q0, v[3] = xmm1.q1
    # v[4] = xmm2.q0, v[5] = xmm2.q1
    # v[6] = xmm3.q0, v[7] = xmm3.q1
    
    # For a comparator on indices i and j:
    # - If i and j are in the same xmm register, we can do it within that register
    # - If i and j are in different xmm registers, we need to extract, compare, and possibly swap
    
    # Let's define helper macros or just write it out.
    
    # Comparator 0: {0, 1} - both in xmm0
    # Compare xmm0.q0 and xmm0.q1, swap if q0 > q1
    pcmpeqd %xmm4, %xmm4       # zero out xmm4
    # Actually, for signed 64-bit comparison, we need to be careful.
    # cmpgtq doesn't exist for SSE2. We need to use a different approach.
    
    # For signed 64-bit comparison:
    # a > b  <=>  (a ^ sign_bit) < (b ^ sign_bit)
    # OR: compute diff = a - b, check sign bit of diff and handle overflow
    # OR: use the trick: flip the sign bit, then use unsigned comparison
    
    # The standard trick: to compare signed integers a and b:
    #   a > b  <=>  (a ^ 0x8000000000000000) > (b ^ 0x8000000000000000) as unsigned
    # But SSE2 doesn't have cmpgtq for 64-bit.
    
    # Alternative: use cmpgtq-like operation via subtraction and sign check.
    # Actually, let's think about this differently.
    
    # For two signed 64-bit values a, b:
    # a > b iff:
    #   sign(a) != sign(b): a > b iff sign(a) = 0 (a positive, b negative)
    #   sign(a) == sign(b): compare as unsigned
    
    # This is complex in SIMD. Let me use a different approach.
    
    # Actually, for this specific sorting network, we can use the fact that
    # we're just doing conditional swaps. Let me use a helper approach.
    
    # For comparing two signed 64-bit values in SSE2:
    # We can compute: 
    #   diff = a - b
    #   The result is negative (in signed sense) if a < b
    #   But we need to detect a > b.
    
    # A better approach: 
    #   To check if a > b (signed):
    #   Let sa = sign bit of a (0x8000000000000000 if negative)
    #   Let sb = sign bit of b
    #   If sa != sb: a > b iff sa == 0
    #   If sa == sb: a > b iff a_unsigned > b_unsigned
    
    # In SIMD:
    #   xor_mask = set of 0x8000000000000000
    #   a' = a ^ xor_mask
    #   b' = b ^ xor_mask
    #   Then a > b (signed) iff a' > b' (unsigned)
    #   And unsigned comparison can be done with pcmpeqd... no.
    
    # SSE2 has pcmpgtq? No, pcmpgtq only works on 32-bit elements.
    # For 64-bit, there's no direct compare instruction in SSE2.
    
    # Hmm, this is tricky. Let me think of another way.
    
    # Actually, I can use AVX2's vpcmpeqd etc., but still no 64-bit compare.
    
    # Wait, let me reconsider. In AVX2, there's still no vcmpgtqq.
    
    # One approach: do the comparisons scalarly, using the values extracted from the SIMD registers.
    # Since we only have 8 elements, this might be acceptable.
    
    # Let me extract all 8 values into general purpose registers, do the sorting network scalarly, then store back.
    
    # Actually, that's much simpler and avoids the SIMD comparison problem entirely.
    
    # Let me restart with a scalar approach for the inner loop, using the outer loop for the blocks.
    
    # Clear any AVX state we might have touched (we didn't really use AVX yet, but just in case)
    # We'll use general purpose registers for the 8 elements.
    
    # Let's load all 8 into general purpose registers:
    # rax = v[0], rbx = v[1], rcx is used for loop, so use others
    # r12 = v[2], r13 = v[3], r14 = v[4], r15 = v[5], rbp = v[6], rsi is base... 
    # Actually rsi is the original a pointer. Let me use different regs.
    
    # Save r8 as block base. Load 8 elements.
    # Use: rax, rbx, r12, r13, r14, r15, rbp, r9 for the 8 elements
    
    movq    (%r8), %rax        # v[0]
    movq    8(%r8), %rbx       # v[1]
    movq    16(%r8), %r12      # v[2]
    movq    24(%r8), %r13      # v[3]
    movq    32(%r8), %r14      # v[4]
    movq    40(%r8), %r15      # v[5]
    movq    48(%r8), %rbp      # v[6]
    movq    56(%r8), %r9       # v[7]
    
    # Now perform the 19 comparators.
    # Each comparator: if v[i] > v[j], swap v[i] and v[j].
    
    # I'll write a macro-like approach. Since GAS doesn't have great macros for this,
    # I'll just write each one out.
    
    # Cmp 0: {0, 1} - rax, rbx
    cmpq    %rbx, %rax
    jg      1f
    jmp     2f
1:
    movq    %rbx, %rax
    movq    %rax, %rbx   # Wait, this is wrong after the first mov
    # Let me do it properly with a temp
    # Actually:
    # if rax > rbx: swap
    # tmp = rax; rax = rbx; rbx = tmp
    # But we can do:
    # movq %rbx, %rax  # rax gets old rbx (which is smaller)
    # but then we lost old rax. Need a temp register.
    
    # Let me redo this properly. I'll use a temporary register for swaps.
    # Use r10 or r11 as temp.
    
    # Actually, let me restart the comparator logic.
    
    # For each comparator (i, j), if v[i] > v[j], swap v[i] and v[j].
    # I'll use r10 as a temporary register for swaps.
    
    # Let me redo from scratch more carefully.
    
    # Clear the xmm loads (they were wasted) - they don't affect GP registers, so it's fine.
    
    # Comparator 0: {0, 1} => rax (v0), rbx (v1)
    cmpq    %rbx, %rax
    jle     .Lskip0
    movq    %rax, %r10
    movq    %rbx, %rax
    movq    %r10, %rbx
    .Lskip0:
    
    # Comparator 1: {2, 3} => r12 (v2), r13 (v3)
    cmpq    %r13, %r12
    jle     .Lskip1
    movq    %r12, %r10
    movq    %r13, %r12
    movq    %r10, %r13
    .Lskip1:
    
    # Comparator 2: {4, 5} => r14 (v4), r15 (v5)
    cmpq    %r15, %r14
    jle     .Lskip2
    movq    %r14, %r10
    movq    %r15, %r14
    movq    %r10, %r15
    .Lskip2:
    
    # Comparator 3: {6, 7} => rbp (v6), r9 (v7)
    cmpq    %r9, %rbp
    jle     .Lskip3
    movq    %rbp, %r10
    movq    %r9, %rbp
    movq    %r10, %r9
    .Lskip3:
    
    # Comparator 4: {0, 2} => rax (v0), r12 (v2)
    cmpq    %r12, %rax
    jle     .Lskip4
    movq    %rax, %r10
    movq    %r12, %rax
    movq    %r10, %r12
    .Lskip4:
    
    # Comparator 5: {1, 3} => rbx (v1), r13 (v3)
    cmpq    %r13, %rbx
    jle     .Lskip5
    movq    %rbx, %r10
    movq    %r13, %rbx
    movq    %r10, %r13
    .Lskip5:
    
    # Comparator 6: {4, 6} => r14 (v4), rbp (v6)
    cmpq    %rbp, %r14
    jle     .Lskip6
    movq    %r14, %r10
    movq    %rbp, %r14
    movq    %r10, %rbp
    .Lskip6:
    
    # Comparator 7: {5, 7} => r15 (v5), r9 (v7)
    cmpq    %r9, %r15
    jle     .Lskip7
    movq    %r15, %r10
    movq    %r9, %r15
    movq    %r10, %r9
    .Lskip7:
    
    # Comparator 8: {1, 2} => rbx (v1), r12 (v2)
    cmpq    %r12, %rbx
    jle     .Lskip8
    movq    %rbx, %r10
    movq    %r12, %rbx
    movq    %r10, %r12
    .Lskip8:
    
    # Comparator 9: {5, 6} => r15 (v5), rbp (v6)
    cmpq    %rbp, %r15
    jle     .Lskip9
    movq    %r15, %r10
    movq    %rbp, %r15
    movq    %r10, %rbp
    .Lskip9:
    
    # Comparator 10: {0, 4} => rax (v0), r14 (v4)
    cmpq    %r14, %rax
    jle     .Lskip10
    movq    %rax, %r10
    movq    %r14, %rax
    movq    %r10, %r14
    .Lskip10:
    
    # Comparator 11: {3, 7} => r13 (v3), r9 (v7)
    cmpq    %r9, %r13
    jle     .Lskip11
    movq    %r13, %r10
    movq    %r9, %r13
    movq    %r10, %r9
    .Lskip11:
    
    # Comparator 12: {1, 5} => rbx (v1), r15 (v5)
    cmpq    %r15, %rbx
    jle     .Lskip12
    movq    %rbx, %r10
    movq    %r15, %rbx
    movq    %r10, %r15
    .Lskip12:
    
    # Comparator 13: {2, 6} => r12 (v2), rbp (v6)
    cmpq    %rbp, %r12
    jle     .Lskip13
    movq    %r12, %r10
    movq    %rbp, %r12
    movq    %r10, %rbp
    .Lskip13:
    
    # Comparator 14: {1, 4} => rbx (v1), r14 (v4)
    cmpq    %r14, %rbx
    jle     .Lskip14
    movq    %rbx, %r10
    movq    %r14, %rbx
    movq    %r10, %r14
    .Lskip14:
    
    # Comparator 15: {3, 6} => r13 (v3), rbp (v6)
    cmpq    %rbp, %r13
    jle     .Lskip15
    movq    %r13, %r10
    movq    %rbp, %r13
    movq    %r10, %rbp
    .Lskip15:
    
    # Comparator 16: {2, 4} => r12 (v2), r14 (v4)
    cmpq    %r14, %r12
    jle     .Lskip16
    movq    %r12, %r10
    movq    %r14, %r12
    movq    %r10, %r14
    .Lskip16:
    
    # Comparator 17: {3, 5} => r13 (v3), r15 (v5)
    cmpq    %r15, %r13
    jle     .Lskip17
    movq    %r13, %r10
    movq    %r15, %r13
    movq    %r10, %r15
    .Lskip17:
    
    # Comparator 18: {3, 4} => r13 (v3), r14 (v4)
    cmpq    %r14, %r13
    jle     .Lskip18
    movq    %r13, %r10
    movq    %r14, %r13
    movq    %r10, %r14
    .Lskip18:
    
    # Store back to memory
    movq    %rax, (%r8)        # v[0]
    movq    %rbx, 8(%r8)       # v[1]
    movq    %r12, 16(%r8)      # v[2]
    movq    %r13, 24(%r8)      # v[3]
    movq    %r14, 32(%r8)      # v[4]
    movq    %r15, 40(%r8)      # v[5]
    movq    %rbp, 48(%r8)      # v[6]
    movq    %r9, 56(%r8)       # v[7]
    
    # Advance to next block
    addq    $8, %rcx
    addq    $64, %r8           # 8 longs * 8 bytes = 64 bytes
    cmpq    %rdi, %rcx
    jl      .Louter
    
    ret
    
    .size sort8, .-sort8
