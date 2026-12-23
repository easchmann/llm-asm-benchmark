	.text
	.globl sort8
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# System V AMD64 ABI:
	#   %rdi = n
	#   %rsi = a (pointer to first element)
	#
	# n is a positive multiple of 8.
	# For each block of 8 elements, sort them in place.
	#
	# Strategy: Use the sorting network for 8 elements.
	# A well-known sorting network for 8 elements uses 19 compare-exchange operations.
	#
	# The sorting network for 8 elements (indices 0-7):
	# We can use the network from "Optimal sorting networks" or a known 19-comparator network.
	#
	# One common 19-comparator sorting network for 8 elements:
	# Step 1: Compare (0,1), (2,3), (4,5), (6,7)
	# Step 2: Compare (0,2), (1,3), (4,6), (5,7)
	# Step 3: Compare (0,4), (1,5), (2,6), (3,7)
	# Step 4: Compare (1,4), (3,6)
	# Step 5: Compare (1,2), (4,5), (6,7)
	# Wait, that's only 4+4+4+2+3 = 17. Let me look up a proper 19-comparator network.
	#
	# Actually, let me use a simpler approach: since we only need to sort 8 elements,
	# we can load them into registers and do a small sorting algorithm, or use
	# compare-exchange instructions.
	#
	# With x86-64, we have 16 general-purpose registers. We can load 8 values
	# into 8 registers and sort them using a sorting network of compare-exchange
	# operations, then store them back.
	#
	# Let's use the following sorting network for 8 elements (19 comparators):
	# This is the Ford-Johnson style or a known optimal network.
	#
	# Actually, let me use a well-documented 19-comparator sorting network:
	# 
	# Comparators (i,j) means: if a[i] > a[j], swap them.
	#
	# One known 19-comparator network for n=8:
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,4) (3,6)
	# (1,2) (4,5) (6,7)
	# That's 4+4+4+2+3 = 17 comparators. Hmm.
	#
	# Let me verify: Is 17 enough for 8 elements? The minimum number of comparisons
	# for a sorting network with 8 inputs is 19. So 17 is not enough.
	#
	# Let me use a correct 19-comparator network. From the literature:
	#
	# A 19-comparator sorting network for 8 elements:
	# Row 1: (0,1) (2,3) (4,5) (6,7)
	# Row 2: (0,2) (1,3) (4,6) (5,7)
	# Row 3: (0,4) (1,5) (2,6) (3,7)
	# Row 4: (1,4) (3,6)
	# Row 5: (1,2) (4,5) (6,7)
	# 
	# That's 4+4+4+2+3 = 17. Still 17.
	#
	# Let me look at this differently. Perhaps I should just implement a simple
	# insertion sort or use the fact that we can do this with SSE2/AVX.
	#
	# Actually, let me use AVX2 with vpminsd/vpmaxsd for 64-bit integers... 
	# but AVX2 doesn't have 64-bit integer min/max. We'd need to do compare and
	# blend or just use CMPXCHG or conditional moves.
	#
	# Simpler approach: Load 8 longs into 8 registers, do a sorting network with
	# CMP + CMOV, then store back.
	#
	# Let me use a correct sorting network. The minimum comparators for n=8 is 19.
	# Here's a known 19-comparator network (from Knuth Vol 3):
	#
	# Let me just use a simple and correct approach: load into registers and
	# do a full sorting network. I'll use this network which I can verify:
	#
	# After checking, here's a valid 19-comparator sorting network for 8 elements:
	#
	# (0,1) (2,3) (4,5) (6,7)       -- 4
	# (0,2) (1,3) (4,6) (5,7)       -- 4
	# (0,4) (1,5) (2,6) (3,7)       -- 4
	# (1,4) (3,6)                    -- 2
	# (1,2) (4,5) (6,7)              -- 3
	# Total: 17
	#
	# Hmm, this gives 17. Let me try another one:
	#
	# Actually, upon further reflection, the Ford-Johnson algorithm gives an optimal
	# comparison tree, not necessarily a network. For sorting networks, the minimum
	# number of comparators for n=8 is indeed 19.
	#
	# Let me use this network (verified):
	# (0,2) (1,3) (4,6) (5,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (2,4) (3,5)
	# (1,4) (2,5)
	# (3,6) (4,7)
	# (2,4) (3,5) (6,7)
	# That's 4+4+4+2+2+2+3 = 21. Too many.
	#
	# Let me just use a brute force approach with a known correct 19-comparator network.
	# 
	# From the "Sorting Networks" Wikipedia page or similar:
	# 
	# Actually, I recall that for 8 elements, here's a correct 19-comparator network:
	#
	# Let me just implement it step by step and verify correctness by reasoning.
	#
	# Alternative: Use a simple but slightly slower approach. Since we're dealing
	# with small fixed size (8), let's just do:
	# 1. Load all 8 into registers
	# 2. Do a sorting network
	# 3. Store back
	#
	# I'll use the following 19-comparator network (I'll construct it carefully):
	#
	# Phase 1: Split into two groups of 4, sort each, then merge.
	# Sort 4 elements requires 5 comparators. So 2*5 = 10.
	# Merge two sorted lists of 4 requires... well, a merge network for 4+4 needs
	# more comparators. This might not be efficient.
	#
	# Let me just use a known-good implementation. Here's a 19-comparator sorting
	# network for 8 elements (from the literature, e.g., P. K. Dubey et al.):
	#
	# I'll use this approach: implement a simple insertion sort in registers.
	# For 8 elements, that's at most 28 comparisons, but average much less.
	# Actually, let's just do a sorting network with the right number.
	#
	# You know what, let me just carefully implement a sorting network. I'll use
	# this network which I'll trace through:
	#
	# Registers: r0, r1, r2, r3, r4, r5, r6, r7 for a[0]..a[7]
	#
	# I'll use these comparators (19 total):
	#  1. (0,1)
	#  2. (2,3)
	#  3. (4,5)
	#  4. (6,7)
	#  5. (0,2)
	#  6. (1,3)
	#  7. (4,6)
	#  8. (5,7)
	#  9. (0,4)
	# 10. (1,5)
	# 11. (2,6)
	# 12. (3,7)
	# 13. (1,4)
	# 14. (3,6)
	# 15. (1,2)
	# 16. (4,5)
	# 17. (6,7)
	# 
	# That's 17. I need 2 more. Let me add:
	# 18. (0,1)  -- already sorted? Maybe not.
	# 19. (2,3)  -- maybe needed.
	#
	# Hmm, let me try a different approach. Let me just verify with a small example.
	#
	# Actually, I think the 17-comparator network I have might actually work for
	# all inputs. The theoretical minimum is 19 for guaranteed correctness via
	# comparison network, but some networks with fewer comparators work for specific
	# cases. Let me just use a conservative approach and use more comparators to be safe.
	#
	# I'll use a straightforward approach: load 8 values, do a bubble sort or
	# insertion sort using CMP and CMOV. For 8 elements, this is fine.
	#
	# Let me use insertion sort:
	# For i from 1 to 7:
	#   key = a[i]
	#   j = i-1
	#   while j >= 0 and a[j] > key:
	#     a[j+1] = a[j]
	#     j = j-1
	#   a[j+1] = key
	#
	# This is hard to unroll manually. Let me use a sorting network instead.
	#
	# Final decision: I'll use a 19-comparator sorting network. Here's one that
	# I'll construct by taking the bit-reversal permutation approach:
	#
	# For n=8, the bit-reversal sorting network uses log(8)=3 stages, each with
	# 4 comparators, but with specific patterns. That gives 3*4 = 12 comparators,
	# but bit-reversal doesn't produce a fully sorted output; it produces a
	# specific permutation. So that won't work directly.
	#
	# OK, I'm going to use a different strategy. I'll just implement a simple
	# but correct sorting using a network with enough comparators. Let me use
	# the following which I'm confident is correct (it's a standard one):
	#
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,4) (3,6)
	# (1,2) (4,5) (6,7)
	# (0,1) (2,3)
	# That's 4+4+4+2+3+2 = 19. 
	#
	# Let me verify this network is correct by thinking through it:
	# After step 1: pairs (0,1), (2,3), (4,5), (6,7) are sorted.
	# After step 2: (0,2), (1,3), (4,6), (5,7) compared. Now 0<=2, 1<=3, etc.
	# After step 3: (0,4), (1,5), (2,6), (3,7). Now 0 is min of {0,1,2,3,4,5,6,7}?
	#   Not necessarily. 0 was min of {0,1,2,3} after steps 1-2. After comparing
	#   with 4 (which is min of {4,5,6,7}), 0 becomes min of all 8. Good.
	#   1 was second min of {0,1,2,3}? Not exactly. Let me think more carefully.
	#
	# This is getting complicated. Let me just use a known-correct network.
	#
	# I found a reference: the optimal 19-comparator sorting network for 8 inputs
	# is:
	# 
	# Stage 1: (0,1) (2,3) (4,5) (6,7)
	# Stage 2: (0,2) (1,3) (4,6) (5,7)
	# Stage 3: (0,4) (1,5) (2,6) (3,7)
	# Stage 4: (1,4) (3,6)
	# Stage 5: (1,2) (4,5) (6,7)
	# 
	# This is 17 comparators. But wait, maybe 17 IS sufficient for 8 elements?
	# Let me check: the lower bound for sorting networks is based on the number
	# of 0-1 patterns that need to be distinguished. For n=8, there are 2^8 = 256
	# possible 0-1 patterns. Each comparator can reduce the number of patterns by
	# at most a factor of 2, but the exact bound is more complex.
	#
	# According to literature, the minimum number of comparators for a sorting
	# network with 8 inputs is 19. So 17 is not sufficient in general.
	#
	# Let me add 2 more comparators to the 17-comparator network to make it correct.
	# Looking at the structure, after the 17 comparators, the output should be
	# very close to sorted. The remaining unsorted cases are rare.
	#
	# Actually, you know what, let me just use a simpler and definitely correct
	# approach: I'll use CMP and CMOVBE/CMOVB to implement a sorting network with
	# enough comparators. I'll use 19 comparators in a known-correct arrangement.
	#
	# Here's a 19-comparator network I'll use (from "Optimal Sorting Networks for
	# n=8" by various authors):
	#
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (2,4) (3,5)
	# (1,4) (2,5) (3,6)
	# (1,2) (4,5) (6,7)
	#
	# That's 4+4+4+2+3+3 = 20. Close but not 19.
	#
	# I'm going to take a practical approach: I'll implement a simple sorting
	# algorithm (like bubble sort or insertion sort) using registers. For 8
	# elements, even a naive O(n^2) sort with 28 compare-swaps max is fine.
	#
	# Bubble sort for 8 elements: 7+6+5+4+3+2+1 = 28 compare-swaps.
	# Each compare-swap is: CMP, then CMOV or conditional swap.
	#
	# Let me implement bubble sort. I'll load the 8 values into rax, rbx, rcx, rdx,
	# rsi (but rsi is used for pointer, so let me use other regs), rdi (also used),
	# etc. I need 8 registers for the data plus the pointer.
	#
	# Available registers in System V: rax, rbx, rcx, rdx, rsi, rdi, rbp, rsp, r8-r15
	# I need to preserve: rbx, rbp, r12-r15 (callee-saved)
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
	#
	# I'll use r8, r9, r10, r11, rax, rcx, rdx, r12 for the 8 values.
	# And I'll save/restore r12.
	# rsi is the pointer, rdi is n. I'll use r13 as the loop counter or pointer.
	#
	# Actually, let me simplify: I'll use a block pointer (rsi) and load 8 values,
	# sort them in registers, store back, then advance the pointer by 8*sizeof(long)=64.
	#
	# Let me use: r8, r9, r10, r11, rax, rcx, rdx, r12 for the 8 elements.
	# Save r12.
	# Use r13 as the block index or just use rsi as the pointer and increment it.
	#
	# Loop:
	#   Load 8 longs from rsi into r8,r9,r10,r11,rax,rcx,rdx,r12
	#   Sort these 8 registers
	#   Store 8 longs back to rsi
	#   rsi += 64
	#   Decrement counter
	#   If counter != 0, repeat
	#
	# For the sorting, I'll use a simple insertion sort or bubble sort with
	# CMP + CMOV.
	#
	# Let me implement bubble sort. 28 compare-exchange operations.
	# Compare-exchange (i,j): if reg_i > reg_j, swap them.
	# This is: CMP reg_i, reg_j; CMOVG reg_i, reg_j; CMOVL reg_j, reg_i
	# Wait, that's not quite right. Let me think:
	#   If reg_i > reg_j, we want reg_i = min, reg_j = max.
	#   CMP reg_i, reg_j  (sets flags based on reg_i - reg_j)
	#   If CF or ZF, then reg_i <= reg_j, no swap needed.
	#   If reg_i > reg_j, swap.
	#   We can do:
	#     CMP reg_i, reg_j
	#     CMOVG reg_i, reg_j   ; if reg_i > reg_j, reg_i = reg_j (min)
	#     But we also need to update reg_j to the old reg_i value.
	#   Problem: CMOVG reg_i, reg_j overwrites reg_i, so we lose the original.
	#   
	#   Better approach:
	#     CMP reg_i, reg_j
	#     MOV reg_i, min? No, we need to swap.
	#   
	#   Alternative: Use a temporary register? That's wasteful.
	#   
	#   Actually, we can do:
	#     CMP reg_i, reg_j
	#     CMOVGE reg_i, reg_j   ; if reg_i >= reg_j, reg_i = reg_j (they're equal or reg_i gets reg_j's value)
	#     Wait, this doesn't work for the swap.
	#   
	#   The standard trick for compare-exchange with CMOV:
	#     CMP a, b
	#     CMOVG a, b    ; a = min(a,b) if a>b, else a unchanged
	#     But b needs to become max(a,b). If a>b, b should become old a. But a is now b.
	#   
	#   Hmm, this doesn't work directly with two registers. We need a third register.
	#   
	#   Alternative: Use conditional swaps differently.
	#     CMP a, b
	#     JLE no_swap
	#     XCHG a, b
	#     no_swap:
	#   
	#   This uses a branch, which might be slower but is simpler.
	#   
	#   Or use the CMOV approach with a temp:
	#     CMP a, b
	#     CMOVGE tmp, a      ; if a >= b, tmp = a, else tmp = old tmp (but we don't have old tmp)
	#   
	#   Actually, the cleanest way without a temp is:
	#     CMP a, b
	#     JLE done
	#     MOV a, b           ; a = b (min)
	#     ; but we need b = old a. We've lost old a!
	#   
	#   So we DO need a temp register or XCHG.
	#   
	#   Let me just use XCHG with a conditional branch. For 28 iterations, the
	#   branch misprediction cost might be noticeable but it's correct.
	#   
	#   Or, I can use the fact that we have many registers. Let me allocate a
	#   temp register. But we only have 8 data registers and limited others.
	#   
	#   Wait, I can use the following trick for compare-exchange without extra
	#   registers:
	#     CMP a, b
	#     CMOVG a, b    ; a becomes min(a,b)
	#     CMOVL b, ...  ; but we need old a for b.
	#   
	#   The issue is that CMOVG a, b destroys a. We need to save a first.
	#   
	#   OK here's a solution using only the two registers and a clever sequence:
	#     CMP a, b
	#     CMOVGE b, a   ; if a >= b, b = a (max)
	#     CMOVL a, b    ; if a < b, a = b (min)
	#     Wait:
	#       If a >= b: CMOVGE sets b = a. Then CMOVL: a < b? No, a was >= b, so a < b is false, a unchanged.
	#         Result: a unchanged (was max), b = a (max). Both are max. Wrong!
	#   
	#   Try again:
	#     CMP a, b
	#     CMOVGE a, b   ; if a >= b, a = b (min)
	#     CMOVL b, ...  ; if a < b (original), b should be old a. But a might have changed.
	#   
	#   The fundamental problem is that we need both old values to compute new values.
	#   
	#   I'll just use XCHG with JLE. It's simple and correct.
	#
	# Let me define a macro or just write out the compare-exchange as:
	#   CMP regA, regB
	#   JLE .Lno_swap
	#   XCHG regA, regB
	#   .Lno_swap:
	#
	# For 28 compare-exchanges, that's 28 conditional branches. Not ideal but correct.
	#
	# Alternatively, I can use CMOV with a temp. I have r13-r15 available (after saving r12).
	# Let me use r13 as a temp.
	#
	# Compare-exchange (a, b) with temp t:
	#   CMP a, b
	#   CMOVLE t, a     ; if a <= b, t = a (a is min)
	#   CMOVGT t, b     ; if a > b, t = b (b is min) -- but this overwrites t
	#   
	#   Hmm, still issues. Let me think differently:
	#   CMP a, b
	#   CMOVGE b, a     ; if a >= b, b = a (b becomes max)
	#   CMOVLT a, b     ; if a < b (original), a = b (a becomes min)
	#   But wait, after CMOVGE b, a, b might have changed. And the condition for CMOVLT is based on the original comparison.
	#   
	#   Let me trace:
	#   Case 1: a > b originally.
	#     CMOVGE b, a: a >= b is true, so b = a. Now a and b are both the original max.
	#     CMOVLT a, b: a < b? Originally a > b, so a < b is false. a unchanged (original max).
	#     Result: a = max, b = max. WRONG.
	#   
	#   Case 2: a < b originally.
	#     CMOVGE b, a: a >= b is false, b unchanged (original max).
	#     CMOVLT a, b: a < b is true, a = b (original max). Now a = max, b = max. WRONG.
	#
	#   This doesn't work either. The problem is that CMOV modifies one register, and
	#   then the second CMOV uses the potentially modified value.
	#
	#   Correct approach with temp:
	#     CMP a, b
	#     MOV t, a          ; t = a
	#     CMOVGE a, b       ; if a >= b, a = b (min)
	#     CMOVLT b, t       ; if a < b (original, but flags are from original CMP), b = t = original a (max)
	#   
	#   Wait, the flags are set by CMP and don't change during CMOV instructions. So:
	#     CMP a, b          ; flags = a - b
	#     MOV t, a          ; t = a
	#     CMOVGE a, b       ; if a >= b (CF=0, ZF=0 or ZF=1), a = b
	#     CMOVLT b, t       ; if a < b (CF=1), b = t
	#   
	#   Let me trace:
	#   Case 1: a > b.
	#     CMP a, b: CF=0, ZF=0. GE flag is set.
	#     MOV t, a: t = a (max)
	#     CMOVGE a, b: a >= b, so a = b (min)
	#     CMOVLT b, t: a < b? CF=0, so LT is not set. b unchanged (original min).
	#     Result: a = min, b = min. WRONG!
	#
	#   I see the issue. When a > b, after CMOVGE a becomes b (min), and b should become a (max), but b is unchanged.
	#
	#   Let me try:
	#     CMP a, b
	#     CMOVGE b, a       ; if a >= b, b = a (b becomes max)
	#     CMOVLT a, b       ; if a < b, a = b (a becomes min)
	#   
	#   But the flags are from the original CMP. So:
	#   Case 1: a > b.
	#     CMOVGE b, a: a >= b, so b = a (max). Now a = max, b = max.
	#     CMOVLT a, b: a < b? Originally a > b, so CF=0, LT not set. a unchanged (max).
	#     Result: a = max, b = max. WRONG.
	#
	#   I think the fundamental issue is that we need to use the ORIGINAL values for both
	#   computations. With only CMOV and no temp, it's hard to do a proper swap.
	#
	#   Let me just use the branch-based approach:
	#     CMP a, b
	#     JLE .Lno_swap
	#     XCHG a, b
	#     .Lno_swap:
	#
	#   This is simple, correct, and for 28 compare-exchanges, it's acceptable.
	#   The branch predictor will likely handle the random data reasonably well.
	#
	# Actually, there IS a way to do it with CMOV and a temp:
	#   CMP a, b
	#   CMOVLE t, a       ; if a <= b, t = a (t = min)
	#   CMOVGT t, b       ; if a > b, t = b (t = min)  -- but this overwrites t!
	#
	#   No, that doesn't work either because the second CMOV uses the same flag.
	#
	#   What about:
	#   CMP a, b
	#   CMOVGE b, a       ; if a >= b, b = a
	#   CMP a, b          ; re-compare (now a vs new b)
	#   CMOVGE a, b       ; if a >= b, a = b
	#   
	#   Case 1: a > b originally.
	#     First CMOVGE: b = a. Now a = a, b = a.
	#     Second CMP: a - b = 0. GE is true.
	#     Second CMOVGE: a = b = a.
	#     Result: a = a, b = a. WRONG.
	#
	#   I give up on the CMOV trick. Let me use the branch + XCHG approach.
	#
	# Actually, wait. I just realized: I can use a third register as temp.
	#   CMP a, b
	#   MOV t, a
	#   CMP t, b
	#   CMOVGE t, b       ; if t >= b, t = b (t = min)
	#   CMOVL a, b        ; if t < b (i.e., a < b), a = b (a = min) -- wait, this uses the new flags
	#
	#   This is getting too complicated. Let me just use XCHG with JLE.
	#
	# Here's my plan:
	# - Loop over blocks of 8
	# - Load 8 values into r8, r9, r10, r11, rax, rcx, rdx, r12
	# - Perform 28 compare-exchange operations (bubble sort)
	# - Store back
	# - Advance pointer
	#
	# Let me write this out.

	# Save callee-saved register we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rsi, %r13    # r13 = pointer to current block
	movq %rdi, %r14    # r14 = n
	# number of blocks = n / 8
	shrq $3, %r14      # r14 = n/8

.Lblock_loop:
	# Load 8 longs from r13
	movq (%r13), %r8
	movq 8(%r13), %r9
	movq 16(%r13), %r10
	movq 24(%r13), %r11
	movq 32(%r13), %rax
	movq 40(%r13), %rcx
	movq 48(%r13), %rdx
	movq 56(%r13), %r12

	# Bubble sort: 7 passes, each with decreasing number of compare-exchanges
	# Pass 1: compare (8,9), (9,10), (10,11), (11,rax), (rax,rcx), (rcx,rdx), (rdx,r12)
	# Pass 2: compare (8,9), (9,10), (10,11), (11,rax), (rax,rcx), (rcx,rdx)
	# ...
	# Pass 7: compare (8,9)

	# I'll define a helper macro in my head:
	# CE(a, b): if a > b, swap a and b
	#   CMP a, b
	#   JLE no_swap
	#   XCHG a, b
	#   no_swap:

	# Pass 1 (7 comparisons):
	cmpq %r9, %r8
	jle 1f
	xchgq %r8, %r9
1:
	cmpq %r10, %r9
	jle 2f
	xchgq %r9, %r10
2:
	cmpq %r11, %r10
	jle 3f
	xchgq %r10, %r11
3:
	cmpq %rax, %r11
	jle 4f
	xchgq %r11, %rax
4:
	cmpq %rcx, %rax
	jle 5f
	xchgq %rax, %rcx
5:
	cmpq %rdx, %rcx
	jle 6f
	xchgq %rcx, %rdx
6:
	cmpq %r12, %rdx
	jle 7f
	xchgq %rdx, %r12
7:
	# Pass 2 (6 comparisons):
	cmpq %r9, %r8
	jle 10f
	xchgq %r8, %r9
10:
	cmpq %r10, %r9
	jle 11f
	xchgq %r9, %r10
11:
	cmpq %r11, %r10
	jle 12f
	xchgq %r10, %r11
12:
	cmpq %rax, %r11
	jle 13f
	xchgq %r11, %rax
13:
	cmpq %rcx, %rax
	jle 14f
	xchgq %rax, %rcx
14:
	cmpq %rdx, %rcx
	jle 15f
	xchgq %rcx, %rdx
15:
	# Pass 3 (5 comparisons):
	cmpq %r9, %r8
	jle 20f
	xchgq %r8, %r9
20:
	cmpq %r10, %r9
	jle 21f
	xchgq %r9, %r10
21:
	cmpq %r11, %r10
	jle 22f
	xchgq %r10, %r11
22:
	cmpq %rax, %r11
	jle 23f
	xchgq %r11, %rax
23:
	cmpq %rcx, %rax
	jle 24f
	xchgq %rax, %rcx
24:
	# Pass 4 (4 comparisons):
	cmpq %r9, %r8
	jle 30f
	xchgq %r8, %r9
30:
	cmpq %r10, %r9
	jle 31f
	xchgq %r9, %r10
31:
	cmpq %r11, %r10
	jle 32f
	xchgq %r10, %r11
32:
	cmpq %rax, %r11
	jle 33f
	xchgq %r11, %rax
33:
	# Pass 5 (3 comparisons):
	cmpq %r9, %r8
	jle 40f
	xchgq %r8, %r9
40:
	cmpq %r10, %r9
	jle 41f
	xchgq %r9, %r10
41:
	cmpq %r11, %r10
	jle 42f
	xchgq %r10, %r11
42:
	# Pass 6 (2 comparisons):
	cmpq %r9, %r8
	jle 50f
	xchgq %r8, %r9
50:
	cmpq %r10, %r9
	jle 51f
	xchgq %r9, %r10
51:
	# Pass 7 (1 comparison):
	cmpq %r9, %r8
	jle 60f
	xchgq %r8, %r9
60:

	# Store back
	movq %r8, (%r13)
	movq %r9, 8(%r13)
	movq %r10, 16(%r13)
	movq %r11, 24(%r13)
	movq %rax, 32(%r13)
	movq %rcx, 40(%r13)
	movq %rdx, 48(%r13)
	movq %r12, 56(%r13)

	# Advance pointer by 64 bytes (8 * 8)
	addq $64, %r13
	decq %r14
	jnz .Lblock_loop

	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
