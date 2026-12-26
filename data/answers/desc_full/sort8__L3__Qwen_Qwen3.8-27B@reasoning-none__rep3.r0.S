	.text
	.globl sort8
	.type sort8, @function
sort8:
	# args: n in %rdi, a in %rsi
	# n is a positive multiple of 8
	# Sort each group of 8 consecutive elements in ascending order in place.

	movq %rdi, %r12		# n -> %r12
	movq %rsi, %rbx		# a -> %rbx

	# number of groups = n / 8
	shr $3, %r12		# %r12 = n/8 (number of groups)

	# loop over groups
.Lgroup_loop:
	testq %r12, %r12
	jz .Ldone

	# load 8 longs from %rbx into registers
	# We'll load into %xmm0..%xmm3 (each holds 2 longs)
	# Actually, let's think about this more carefully.
	# 
	# For sorting 8 elements, we can use a comparison network.
	# A well-known optimal (or near-optimal) sorting network for 8 elements
	# uses 19 comparators. But let me think of a simpler approach.
	#
	# Alternative: load into 8 separate registers and do pairwise swaps.
	# But with SSE/AVX, we can do this more efficiently.
	#
	# Let's use a simple approach: load the 8 elements, sort them using
	# a comparison network implemented with SSE2 integer compare and blend.
	#
	# Actually, the simplest correct approach for 8 elements:
	# Use a sorting network. For 8 elements, the optimal network has 19
	# comparators. But let's use a simpler one or just do insertion/selection.
	#
	# Wait - let me reconsider. The simplest approach that's correct:
	# Load 8 values, sort them using a known 8-element sorting network.
	#
	# A standard 8-sorting network (from Knuth, or known minimal networks):
	# One well-known network for 8 elements uses 19 comparators.
	# Let me use a specific one.
	#
	# Actually, let me just use a simple approach: load into general registers,
	# do comparison/swaps, store back. This is simpler to verify correctness.
	#
	# Plan:
	# Load 8 longs into %rax, %rcx, %rdx, %rbx... wait, %rbx is base pointer.
	# Let me use different registers.
	#
	# Base pointer for current group: %r13
	# Load 8 longs:
	#   v0 = *(long*)(%r13 + 0)
	#   v1 = *(long*)(%r13 + 8)
	#   ...
	#   v7 = *(long*)(%r13 + 56)
	#
	# Sort v0..v7 in ascending order using comparison swaps.
	#
	# I'll use a simple bubble-sort-like or insertion approach, but since it's
	# fixed 8 elements, let's just do a full sort with pairwise comparisons.
	#
	# Let me use this strategy: load into %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %r14
	# Then do sorting network comparisons and swaps.
	#
	# For a sorting network on 8 elements, I'll use the following (a known 19-comparator network):
	# Round 1: (0,1) (2,3) (4,5) (6,7)
	# Round 2: (0,2) (1,3) (4,6) (5,7)
	# Round 3: (0,4) (1,5) (2,6) (3,7)
	# Round 4: (1,2) (3,4) (5,6)
	# Round 5: (1,4) (3,5)
	# Round 6: (2,4)
	# Round 7: (2,3) (4,5)
	# 
	# Wait, let me verify this is correct. Actually, let me use a well-known network.
	#
	# The 8-element sorting network from Knuth (TAOCP Vol 3, 5.3.2) or from
	# standard references:
	#
	# A common 19-comparator network for 8:
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,2) (3,4) (5,6)
	# (1,4) (3,5)
	# (2,4)
	# (2,3) (4,5)
	#
	# Let me count: 4+4+4+3+2+1+2 = 20. Hmm, that's 20.
	#
	# Actually the optimal is 19. Let me use a different known network.
	#
	# From http://www.tams.informatik.tu-cottbus.de/courses/0506/sorting_networks.pdf
	# or similar references, a 19-comparator network for 8:
	#
	# (0,4) (1,5) (2,6) (3,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (1,2) (3,4) (5,6)
	# (2,4)
	# (2,3) (4,5)
	# (1,2) (3,4)
	#
	# Count: 4+4+4+3+1+2+2 = 20. Still 20.
	#
	# Let me just use a simple correct approach rather than optimizing for minimal comparators.
	# I'll use a simple insertion sort on 8 elements loaded into registers.
	#
	# Actually, the simplest correct approach: just do a nested loop of comparisons and swaps.
	# For 8 elements, that's at most 28 comparisons in the worst case for bubble sort.
	#
	# Let me just load the 8 values and do a simple sort. I'll use these registers:
	# v0 = %r14
	# v1 = %r15
	# v2 = %r8
	# v3 = %r9
	# v4 = %r10
	# v5 = %r11
	# v6 = %r12 (wait, %r12 is counter, let me use %r13 for base)
	# v7 = %rax
	#
	# Wait, I need %r12 for the loop counter. Let me reorganize.
	#
	# %r12 = number of groups remaining
	# %r13 = base pointer to current group
	#
	# For the 8 values, I can use: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %r14
	# That's 8 registers.
	#
	# Let me reload: %r12 = n/8, %r13 = a
	# Loop:
	#   Load 8 values from %r13
	#   Sort them
	#   Store them back to %r13
	#   %r13 += 64
	#   %r12--
	#   If %r12 != 0, repeat

	# Let me restart with a cleaner approach.

	# I'll load the 8 values into 8 general-purpose registers, sort using a
	# simple comparison-based approach (like selection sort or just nested swaps),
	# and store back.

	# Registers for the 8 values:
	# v0 = %rax
	# v1 = %rcx
	# v2 = %rdx
	# v3 = %r8
	# v4 = %r9
	# v5 = %r10
	# v6 = %r11
	# v7 = %r14

	# Loop:
	#   movq 0(%r13), %rax
	#   movq 8(%r13), %rcx
	#   movq 16(%r13), %rdx
	#   movq 24(%r13), %r8
	#   movq 32(%r13), %r9
	#   movq 40(%r13), %r10
	#   movq 48(%r13), %r11
	#   movq 56(%r13), %r14
	#
	#   Sort v0..v7 in place using comparison swaps
	#
	#   Store back:
	#   movq %rax, 0(%r13)
	#   movq %rcx, 8(%r13)
	#   etc.

	# For sorting, I'll use a simple approach: for each pair (i,j) where i<j,
	# if v[i] > v[j], swap them. This is bubble-sort-like but does all pairs.
	# Actually, to guarantee sorted order, I need to do this properly.
	#
	# The simplest correct method: do a full pass of comparisons.
	# For i from 0 to 6:
	#   for j from i+1 to 7:
	#     if v[i] > v[j]: swap(v[i], v[j])
	#
	# This is O(n^2) = 28 comparisons for n=8, but it guarantees sorted order.
	#
	# Let me implement this. I'll use cmov for swaps to avoid branches.
	#
	# Swap two registers using cmov:
	#   mov reg1, tmp
	#   cmovg tmp, reg2   # if reg1 > reg2, tmp = reg2
	#   cmovg reg1, reg2  # if reg1 > reg2, reg1 = reg2 (original tmp)
	#
	# Wait, that's not quite right. Let me think:
	#   To swap a and b if a > b:
	#   mov a, tmp
	#   cmovg tmp, b    # if a > b, tmp = b
	#   cmovg a, b      # if a > b, a = b
	#   # Now if a > b was true: a = b_old, tmp = b_old. But we need a = b_old, b = a_old.
	#   # This doesn't work directly.
	#
	# Better:
	#   cmp a, b
	#   cmovg a, b     # if a > b, a = b
	#   cmovg b, <original a>
	# But we lost original a.
	#
	# Standard swap with cmov:
	#   mov a, tmp
	#   cmp a, b
	#   cmovg a, b     # if a > b, a := b
	#   cmovg b, tmp   # if a > b (original comparison), b := tmp (original a)
	#
	# Wait, after "cmovg a, b", the condition codes are still from "cmp a, b"? 
	# No, cmov doesn't change condition codes. So:
	#   cmp a, b
	#   mov a, tmp
	#   cmovg a, b
	#   cmovg b, tmp
	#
	# Hmm, but we need to be careful. Let me trace:
	# Before: a = A, b = B
	# cmp a, b  -> sets flags based on A - B
	# mov a, tmp -> tmp = A
	# cmovg a, b -> if A > B, a = B; else a = A (unchanged)
	# cmovg b, tmp -> if A > B, b = A; else b = B (unchanged)
	#
	# So after: if A > B: a = B, b = A. Else: a = A, b = B. 
	# That's a conditional swap! Great.

	# So for each pair (i, j), I do:
	#   cmp vi, vj
	#   mov vi, tmp
	#   cmovg vi, vj
	#   cmovg vj, tmp

	# This is correct but uses a temporary register. I have %rdi and %rsi available?
	# Wait, %rdi had n (now in %r12), %rsi had a (now in %r13). So %rdi and %rsi are free?
	# Actually, I should save/restore caller-saved registers. In System V, %rax, %rcx, %rdx, %rsi, %rdi, %r8-%r11 are caller-saved.
	# So I need to preserve %rbx, %rbp, %rsp, %r12-%r15. I'm using %r12 and %r13, so I need to save/restore those.
	# Actually, I can just be careful. Let me save %r12, %r13 at entry and restore at exit.
	# Or better, let me not use %r12 and %r13, and instead use other registers.
	#
	# Hmm, let me just save and restore the callee-saved registers I use.
	# I'll use: %r12, %r13, %rbx (maybe), and I need a temp register for swaps.
	#
	# Let me use %rax as a temp for swaps (it's caller-saved so I don't need to preserve it,
	# but I'm using it for one of the values...). 
	#
	# Let me restructure: use %r15 as a temp for swaps. %r15 is callee-saved, so I need to save/restore it.
	#
	# Actually, let me just save all callee-saved registers I use: %rbx, %r12, %r13, %r14, %r15.
	#
	# Let me restart the implementation:

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# %r12 = n, %r13 = a
	movq %rdi, %r12
	movq %rsi, %r13

	# %r15 = n / 8 (number of groups)
	movq %r12, %r15
	shr $3, %r15

.Lmain_loop:
	testq %r15, %r15
	jz .Lend_loop

	# Load 8 values from %r13
	movq 0(%r13), %rax      # v0
	movq 8(%r13), %rcx      # v1
	movq 16(%r13), %rdx     # v2
	movq 24(%r13), %r8      # v3
	movq 32(%r13), %r9      # v4
	movq 40(%r13), %r10     # v5
	movq 48(%r13), %r11     # v6
	movq 56(%r13), %r14     # v7

	# Sort v0..v7 using pairwise comparisons and conditional swaps.
	# For each pair (i, j) with i < j, if v[i] > v[j], swap.
	# This requires all C(8,2) = 28 pairs, but we can do it in a specific order
	# to ensure correctness. Actually, just doing all pairs in any order where
	# each pair is compared at least once does NOT guarantee sorted order.
	#
	# The correct simple approach: do multiple passes. Or use a proper sorting algorithm.
	#
	# Simplest correct approach: selection sort.
	# For i = 0 to 6:
	#   Find min in v[i..v7], swap with v[i]
	#
	# Or: bubble sort.
	# For i = 0 to 6:
	#   For j = i+1 to 7:
	#     if v[i] > v[j]: swap(v[i], v[j])
	#
	# The second approach (nested loop where we compare v[i] with each v[j] for j>i
	# and swap if needed) is actually a form of selection sort and guarantees
	# that after the outer loop completes, the array is sorted. Let me verify:
	#
	# After i=0: v[0] is the minimum of all 8.
	# After i=1: v[1] is the minimum of v[1..7] (which are the remaining 7).
	# etc.
	# Yes, this works!
	#
	# So the algorithm is:
	# for i in 0..6:
	#   for j in i+1..7:
	#     if v[i] > v[j]: swap(v[i], v[j])
	#
	# This requires:
	# i=0: j=1,2,3,4,5,6,7 (7 comparisons)
	# i=1: j=2,3,4,5,6,7 (6 comparisons)
	# i=2: j=3,4,5,6,7 (5 comparisons)
	# i=3: j=4,5,6,7 (4 comparisons)
	# i=4: j=5,6,7 (3 comparisons)
	# i=5: j=6,7 (2 comparisons)
	# i=6: j=7 (1 comparison)
	# Total: 7+6+5+4+3+2+1 = 28 comparisons.
	#
	# Each comparison+swap uses 4 instructions (cmp, mov, cmovg, cmovg) plus the mov.
	# Actually: cmp, mov <src> to tmp, cmovg <dst> <src>, cmovg <src> tmp. That's 4 instructions.
	# 28 * 4 = 112 instructions per group. That's fine.

	# I'll use %r15 as the temp register for swaps.
	# Wait, I'm using %r15 for the loop counter! Let me use %rax as temp when possible,
	# or use another register. Let me use %rbx as temp (it's saved).

	# Actually, let me use a different register for the loop counter to free up %r15.
	# Let me use %r12 for the loop counter (number of groups remaining) and %r15 for temp.
	# Wait, %r12 = n originally. Let me just reload.

	# Hmm, let me just use %rbx as the temp register for swaps. %rbx is callee-saved and already saved.

	# Selection sort: for i=0 to 6, for j=i+1 to 7, compare and swap if needed.

	# i=0, j=1: compare %rax (v0) and %rcx (v1)
	cmpq %rcx, %rax
	movq %rax, %rbx
	cmovgq %rcx, %rax
	cmovgq %rbx, %rcx

	# i=0, j=2: compare %rax (v0) and %rdx (v2)
	cmpq %rdx, %rax
	movq %rax, %rbx
	cmovgq %rdx, %rax
	cmovgq %rbx, %rdx

	# i=0, j=3: compare %rax (v0) and %r8 (v3)
	cmpq %r8, %rax
	movq %rax, %rbx
	cmovgq %r8, %rax
	cmovgq %rbx, %r8

	# i=0, j=4: compare %rax (v0) and %r9 (v4)
	cmpq %r9, %rax
	movq %rax, %rbx
	cmovgq %r9, %rax
	cmovgq %rbx, %r9

	# i=0, j=5: compare %rax (v0) and %r10 (v5)
	cmpq %r10, %rax
	movq %rax, %rbx
	cmovgq %r10, %rax
	cmovgq %rbx, %r10

	# i=0, j=6: compare %rax (v0) and %r11 (v6)
	cmpq %r11, %rax
	movq %rax, %rbx
	cmovgq %r11, %rax
	cmovgq %rbx, %r11

	# i=0, j=7: compare %rax (v0) and %r14 (v7)
	cmpq %r14, %rax
	movq %rax, %rbx
	cmovgq %r14, %rax
	cmovgq %rbx, %r14

	# i=1, j=2: compare %rcx (v1) and %rdx (v2)
	cmpq %rdx, %rcx
	movq %rcx, %rbx
	cmovgq %rdx, %rcx
	cmovgq %rbx, %rdx

	# i=1, j=3: compare %rcx (v1) and %r8 (v3)
	cmpq %r8, %rcx
	movq %rcx, %rbx
	cmovgq %r8, %rcx
	cmovgq %rbx, %r8

	# i=1, j=4: compare %rcx (v1) and %r9 (v4)
	cmpq %r9, %rcx
	movq %rcx, %rbx
	cmovgq %r9, %rcx
	cmovgq %rbx, %r9

	# i=1, j=5: compare %rcx (v1) and %r10 (v5)
	cmpq %r10, %rcx
	movq %rcx, %rbx
	cmovgq %r10, %rcx
	cmovgq %rbx, %r10

	# i=1, j=6: compare %rcx (v1) and %r11 (v6)
	cmpq %r11, %rcx
	movq %rcx, %rbx
	cmovgq %r11, %rcx
	cmovgq %rbx, %r11

	# i=1, j=7: compare %rcx (v1) and %r14 (v7)
	cmpq %r14, %rcx
	movq %rcx, %rbx
	cmovgq %r14, %rcx
	cmovgq %rbx, %r14

	# i=2, j=3: compare %rdx (v2) and %r8 (v3)
	cmpq %r8, %rdx
	movq %rdx, %rbx
	cmovgq %r8, %rdx
	cmovgq %rbx, %r8

	# i=2, j=4: compare %rdx (v2) and %r9 (v4)
	cmpq %r9, %rdx
	movq %rdx, %rbx
	cmovgq %r9, %rdx
	cmovgq %rbx, %r9

	# i=2, j=5: compare %rdx (v2) and %r10 (v5)
	cmpq %r10, %rdx
	movq %rdx, %rbx
	cmovgq %r10, %rdx
	cmovgq %rbx, %r10

	# i=2, j=6: compare %rdx (v2) and %r11 (v6)
	cmpq %r11, %rdx
	movq %rdx, %rbx
	cmovgq %r11, %rdx
	cmovgq %rbx, %r11

	# i=2, j=7: compare %rdx (v2) and %r14 (v7)
	cmpq %r14, %rdx
	movq %rdx, %rbx
	cmovgq %r14, %rdx
	cmovgq %rbx, %r14

	# i=3, j=4: compare %r8 (v3) and %r9 (v4)
	cmpq %r9, %r8
	movq %r8, %rbx
	cmovgq %r9, %r8
	cmovgq %rbx, %r9

	# i=3, j=5: compare %r8 (v3) and %r10 (v5)
	cmpq %r10, %r8
	movq %r8, %rbx
	cmovgq %r10, %r8
	cmovgq %rbx, %r10

	# i=3, j=6: compare %r8 (v3) and %r11 (v6)
	cmpq %r11, %r8
	movq %r8, %rbx
	cmovgq %r11, %r8
	cmovgq %rbx, %r11

	# i=3, j=7: compare %r8 (v3) and %r14 (v7)
	cmpq %r14, %r8
	movq %r8, %rbx
	cmovgq %r14, %r8
	cmovgq %rbx, %r14

	# i=4, j=5: compare %r9 (v4) and %r10 (v5)
	cmpq %r10, %r9
	movq %r9, %rbx
	cmovgq %r10, %r9
	cmovgq %rbx, %r10

	# i=4, j=6: compare %r9 (v4) and %r11 (v6)
	cmpq %r11, %r9
	movq %r9, %rbx
	cmovgq %r11, %r9
	cmovgq %rbx, %r11

	# i=4, j=7: compare %r9 (v4) and %r14 (v7)
	cmpq %r14, %r9
	movq %r9, %rbx
	cmovgq %r14, %r9
	cmovgq %rbx, %r14

	# i=5, j=6: compare %r10 (v5) and %r11 (v6)
	cmpq %r11, %r10
	movq %r10, %rbx
	cmovgq %r11, %r10
	cmovgq %rbx, %r11

	# i=5, j=7: compare %r10 (v5) and %r14 (v7)
	cmpq %r14, %r10
	movq %r10, %rbx
	cmovgq %r14, %r10
	cmovgq %rbx, %r14

	# i=6, j=7: compare %r11 (v6) and %r14 (v7)
	cmpq %r14, %r11
	movq %r11, %rbx
	cmovgq %r14, %r11
	cmovgq %rbx, %r14

	# Store back
	movq %rax, 0(%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %r9, 32(%r13)
	movq %r10, 40(%r13)
	movq %r11, 48(%r13)
	movq %r14, 56(%r13)

	# Advance to next group
	lea 64(%r13), %r13
	decq %r15
	jmp .Lmain_loop

.Lend_loop:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret

	.size sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
