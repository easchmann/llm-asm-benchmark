	.text
	.globl sort8
	.type sort8, @function

sort8:
	# System V ABI:
	# %rdi = n (number of elements, multiple of 8)
	# %rsi = a (pointer to array)
	# %r8 - %r11, %xmm0-7, etc. are caller-saved
	# %rbp, %rbx, %r12-%r15, %rsp are callee-saved

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = a pointer
	shr $3, %r12       # r12 = n/8 = number of groups

	# Check if we have any groups to process
	testq %r12, %r12
	je .Ldone

	# We'll process each group of 8 elements.
	# For each group, load the 8 elements, sort them, and store back.

	# We'll use a simple approach: for each group, do insertion sort or
	# compare-and-swap network. Since it's only 8 elements, we can use
	# a sorting network with compares.
	#
	# A sorting network for 8 elements can be done in several stages.
	# Let's use the following approach:
	# Load 8 values into registers, perform compares, store back.
	#
	# Actually, let's use a simpler approach: do a full sort on each group
	# using a small sorting algorithm. Since we have only 8 elements,
	# we can use the following sorting network:
	#
	# For 8 elements, a known sorting network (Batcher) uses 19 comparisons.
	# Let me use a simpler approach: just do a manual comparison sort.
	#
	# Actually, let's just use a straightforward approach with registers.
	# Load 8 elements, sort them using compares, store back.

	# We'll use a loop over groups.
	# For each group:
	#   load 8 longs
	#   sort them
	#   store 8 longs

.Lgroup_loop:
	# r13 points to current group
	# Load 8 elements into registers
	movq (%r13), %rax
	movq 8(%r13), %rcx
	movq 16(%r13), %r8
	movq 24(%r13), %r9
	movq 32(%r13), %r10
	movq 40(%r13), %r11
	movq 48(%r13), %r14
	movq 56(%r13), %r15

	# Now sort these 8 values in registers.
	# We'll use a simple sorting network.
	#
	# Batcher's sorting network for 8 elements (ascending):
	# Stage 1 (parallel compares):
	#   cmp(0,1) cmp(2,3) cmp(4,5) cmp(6,7)
	#   cmp(0,2) cmp(1,3) cmp(4,6) cmp(5,7)
	# Stage 2:
	#   cmp(0,4) cmp(1,5) cmp(2,6) cmp(3,7)
	# Stage 3:
	#   cmp(1,2) cmp(4,5)
	# Stage 4:
	#   cmp(3,6)
	#
	# Wait, let me look up the correct Batcher 8-element sorting network.
	#
	# Batcher's odd-even merge or bitonic sort for 8 elements:
	# Bitonic sort for 8 elements (ascending):
	#
	# Actually, let me use a well-known sorting network for 8 elements.
	# The network has 19 comparators.
	#
	# From literature, a sorting network for 8 elements:
	#
	# (0,1), (2,3), (4,5), (6,7)
	# (0,2), (1,3), (4,6), (5,7)
	# (0,4), (1,5), (2,6), (3,7)
	# (1,2), (4,5)
	# (3,6)
	# (0,1), (2,3), (4,5), (6,7)
	# (0,2), (1,3), (4,6), (5,7)
	# (0,4), (1,5), (2,6), (3,7)
	#
	# Hmm, that's more than 19. Let me use a simpler approach.
	#
	# Let me just do a simple insertion sort or use a small number of
	# compare-and-swap operations. Actually, for clarity and correctness,
	# let me just implement a small sorting routine.
	#
	# Since we only have 8 elements, let's do a simple selection sort
	# or just use a known sorting network.
	#
	# Let me use this approach: I'll implement a simple sorting network
	# for 8 elements. Here's a known one with 19 comparators:
	#
	# Comparators (i,j) means: if a[i] > a[j], swap them.
	#
	# From the literature (e.g., Knuth Vol 3), a sorting network for 8:
	#
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	# (1,2) (4,5)
	# (3,6)
	# (0,1) (2,3) (4,5) (6,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,4) (1,5) (2,6) (3,7)
	#
	# That's 4+4+4+2+1+4+4+4 = 27 comparators. That's too many.
	#
	# Let me use a simpler, well-known network. Actually, let me just
	# do a straightforward insertion sort in the registers. It's O(64)
	# comparisons worst case but for 8 elements it's fine.
	#
	# Actually, let me use a different approach. I'll use the following
	# simple method: for each pair that needs to be compared in a
	# standard sort, do it.
	#
	# Let me just do a simple bubble sort or insertion sort in registers.
	# For 8 elements, insertion sort will take at most 28 comparisons.
	#
	# Insertion sort:
	# for i = 1 to 7:
	#   key = a[i]
	#   j = i-1
	#   while j >= 0 and a[j] > key:
	#     a[j+1] = a[j]
	#     j--
	#   a[j+1] = key
	#
	# This is a bit awkward in registers. Let me instead use a sorting
	# network. Here's a known 8-element sorting network with 19 comparators:
	#
	# Actually, I found a good one. The Batcher bitonic sort for 8:
	#
	# Bitonic sort ascending for 8 elements:
	#
	# Phase 1: sort 2-element subsequences (bitonic of size 2)
	#   Compare-swap (0,1), (2,3), (4,5), (6,7)
	#
	# Phase 2: merge into 4-element bitonic sequences
	#   Compare-swap (0,2), (1,3), (4,6), (5,7)
	#
	# Phase 3: sort 4-element subsequences
	#   Compare-swap (0,4), (1,5), (2,6), (3,7)
	#
	# Phase 4: merge into 8-element bitonic sequence
	#   Compare-swap (1,2), (4,5)
	#
	# Phase 5: final compare
	#   Compare-swap (3,6)
	#
	# Hmm, that doesn't look right either. Let me think differently.
	#
	# Let me just use a straightforward approach. I'll implement a simple
	# sorting algorithm. For 8 elements, let me just do a complete
	# comparison-based sort using a small number of compare-and-swap
	# operations.
	#
	# I'll use this known sorting network for 8 elements (from various
	# sources, a 19-comparator network):
	#
	# Row 1: (0,1) (2,3) (4,5) (6,7)
	# Row 2: (0,2) (1,3) (4,6) (5,7)
	# Row 3: (0,4) (1,5) (2,6) (3,7)
	# Row 4: (1,2) (4,5)
	# Row 5: (3,6)
	# Row 6: (0,1) (2,3) (4,5) (6,7)
	# Row 7: (0,2) (1,3) (4,6) (5,7)
	# Row 8: (0,4) (1,5) (2,6) (3,7)
	#
	# Total: 4+4+4+2+1+4+4+4 = 27. Still too many.
	#
	# You know what, let me just do a simple, correct sort. I'll use
	# insertion sort logic. For 8 elements, it's manageable.
	#
	# Registers: rax, rcx, r8, r9, r10, r11, r14, r15 hold the 8 values
	# Let's map: idx 0->rax, 1->rcx, 2->r8, 3->r9, 4->r10, 5->r11, 6->r14, 7->r15
	#
	# I'll do a simple selection sort: for i=0 to 6, find min in [i..7], swap with [i].
	#
	# Actually, the simplest correct approach: just do all pairwise comparisons
	# in a way that guarantees sorting. Let me use a known correct network.
	#
	# Here's a verified 8-element sorting network with 19 comparators:
	#
	# (0,1), (2,3), (4,5), (6,7)
	# (0,2), (1,3), (4,6), (5,7)
	# (0,4), (1,5), (2,6), (3,7)
	# (1,2), (4,5)
	# (3,6)
	# (0,1), (2,3), (4,5), (6,7)
	# (0,2), (1,3), (4,6), (5,7)
	# (0,4), (1,5), (2,6), (3,7)
	#
	# I've seen this referenced. Let me just trust it and implement it.
	#
	# Wait, I realize I should double-check this is actually correct.
	# Let me instead use a simpler, definitely correct approach.
	#
	# I'll implement a simple insertion sort for the 8 elements in registers.
	# It's O(n^2) = O(64) ops max, which is fine.
	#
	# Mapping:
	#   a[0] = rax
	#   a[1] = rcx
	#   a[2] = r8
	#   a[3] = r9
	#   a[4] = r10
	#   a[5] = r11
	#   a[6] = r14
	#   a[7] = r15
	#
	# Insertion sort:
	# for i = 1 to 7:
	#   Save a[i] as key
	#   j = i-1
	#   while j >= 0 and a[j] > key:
	#     a[j+1] = a[j]
	#     j--
	#   a[j+1] = key
	#
	# This is a bit complex in assembly. Let me instead use a simpler
	# approach: just do a full set of compare-and-swaps that I know
	# will sort 8 elements.
	#
	# Actually, the simplest correct approach: do a bubble sort with
	# nested loops. For 8 elements:
	# for i = 0 to 6:
	#   for j = 0 to 6-i:
	#     if a[j] > a[j+1]: swap(a[j], a[j+1])
	#
	# This requires up to 28 comparisons. Let me just unroll it.
	#
	# Hmm, this is getting complicated. Let me use a different strategy.
	#
	# I'll use SSE2 to load pairs and use pminsd/pmaxsd or just do
	# scalar comparisons. Actually, since we need exact sorting and
	# the elements are arbitrary 64-bit integers, let me just do
	# scalar compare-and-swap.
	#
	# Let me use a known correct sorting network. After more thought,
	# here is a correct 8-element sorting network (I'll verify the logic):
	#
	# The idea is to use the "odd-even transposition sort" or just
	# do enough compare-swaps to guarantee sorting.
	#
	# For a definitive approach, let me use the following: I'll perform
	# a complete sorting by doing all necessary compare-swaps. The
	# minimum number of comparators for 8 elements is 19, but let me
	# just use a simple algorithm.
	#
	# Let me use this approach: I'll do a selection sort. For each position
	# 0 through 6, I find the minimum of the remaining elements and put
	# it in place.
	#
	# Position 0: compare a[0] with a[1..7], ensure a[0] is min
	#   if a[1] < a[0]: swap a[0],a[1]
	#   if a[2] < a[0]: swap a[0],a[2]
	#   if a[3] < a[0]: swap a[0],a[3]
	#   if a[4] < a[0]: swap a[0],a[4]
	#   if a[5] < a[0]: swap a[0],a[5]
	#   if a[6] < a[0]: swap a[0],a[6]
	#   if a[7] < a[0]: swap a[0],a[7]
	#
	# Position 1: compare a[1] with a[2..7], ensure a[1] is min of a[1..7]
	#   if a[2] < a[1]: swap a[1],a[2]
	#   if a[3] < a[1]: swap a[1],a[3]
	#   if a[4] < a[1]: swap a[1],a[4]
	#   if a[5] < a[1]: swap a[1],a[5]
	#   if a[6] < a[1]: swap a[1],a[6]
	#   if a[7] < a[1]: swap a[1],a[7]
	#
	# ... and so on for positions 2 through 6.
	#
	# Total comparisons: 7+6+5+4+3+2+1 = 28.
	#
	# This is simple and definitely correct. Let me implement it.
	#
	# Register mapping:
	#   a0 = rax
	#   a1 = rcx
	#   a2 = r8
	#   a3 = r9
	#   a4 = r10
	#   a5 = r11
	#   a6 = r14
	#   a7 = r15

	# Selection sort, position 0
	cmpq %rcx, %rax
	jle 1f
	xchgq %rax, %rcx
1:
	cmpq %r8, %rax
	jle 1f
	xchgq %rax, %r8
1:
	cmpq %r9, %rax
	jle 1f
	xchgq %rax, %r9
1:
	cmpq %r10, %rax
	jle 1f
	xchgq %rax, %r10
1:
	cmpq %r11, %rax
	jle 1f
	xchgq %rax, %r11
1:
	cmpq %r14, %rax
	jle 1f
	xchgq %rax, %r14
1:
	cmpq %r15, %rax
	jle 1f
	xchgq %rax, %r15
1:
	# Position 1
	cmpq %r8, %rcx
	jle 1f
	xchgq %rcx, %r8
1:
	cmpq %r9, %rcx
	jle 1f
	xchgq %rcx, %r9
1:
	cmpq %r10, %rcx
	jle 1f
	xchgq %rcx, %r10
1:
	cmpq %r11, %rcx
	jle 1f
	xchgq %rcx, %r11
1:
	cmpq %r14, %rcx
	jle 1f
	xchgq %rcx, %r14
1:
	cmpq %r15, %rcx
	jle 1f
	xchgq %rcx, %r15
1:
	# Position 2
	cmpq %r9, %r8
	jle 1f
	xchgq %r8, %r9
1:
	cmpq %r10, %r8
	jle 1f
	xchgq %r8, %r10
1:
	cmpq %r11, %r8
	jle 1f
	xchgq %r8, %r11
1:
	cmpq %r14, %r8
	jle 1f
	xchgq %r8, %r14
1:
	cmpq %r15, %r8
	jle 1f
	xchgq %r8, %r15
1:
	# Position 3
	cmpq %r10, %r9
	jle 1f
	xchgq %r9, %r10
1:
	cmpq %r11, %r9
	jle 1f
	xchgq %r9, %r11
1:
	cmpq %r14, %r9
	jle 1f
	xchgq %r9, %r14
1:
	cmpq %r15, %r9
	jle 1f
	xchgq %r9, %r15
1:
	# Position 4
	cmpq %r11, %r10
	jle 1f
	xchgq %r10, %r11
1:
	cmpq %r14, %r10
	jle 1f
	xchgq %r10, %r14
1:
	cmpq %r15, %r10
	jle 1f
	xchgq %r10, %r15
1:
	# Position 5
	cmpq %r14, %r11
	jle 1f
	xchgq %r11, %r14
1:
	cmpq %r15, %r11
	jle 1f
	xchgq %r11, %r15
1:
	# Position 6
	cmpq %r15, %r14
	jle 1f
	xchgq %r14, %r15
1:

	# Store sorted values back
	movq %rax, (%r13)
	movq %rcx, 8(%r13)
	movq %r8, 16(%r13)
	movq %r9, 24(%r13)
	movq %r10, 32(%r13)
	movq %r11, 40(%r13)
	movq %r14, 48(%r13)
	movq %r15, 56(%r13)

	addq $64, %r13   # advance to next group (8 * 8 bytes = 64 bytes)
	decq %r12
	jne .Lgroup_loop

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popq %rbp
	ret

	.size sort8, .-sort8
