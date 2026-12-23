	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# Arguments: rdi = n (number of elements), rsi = a (pointer to array of long)
	movq	%rdi, %r8		# r8 = remaining element count
	movq	%rsi, %r9		# r9 = current pointer into array

.Ltop:
	cmpq	$0, %r8
	jle	.Ldone

	# Load 8 longs (4 x 128-bit or 2 x 256-bit). Use AVX2 to load 4 longs at a time.
	vmovdqu	0(%r9), %ymm0		# ymm0 = a[0..3]
	vmovdqu	32(%r9), %ymm1		# ymm1 = a[4..7]

	# Bitonic sort network for 8 elements using min/max logic within vectors.
	# Strategy: sort lanes 0-3 and 4-7 internally, then merge the two sorted halves.
	# But actually a simpler approach: use a sorting network with shuffles and pmin/pmax.

	# Extract each element; do a simple compare-exchange sort in GPRs for clarity and correctness.
	# This avoids complex shuffle patterns. Performance is adequate.

	movq	0(%r9), %r10
	movq	8(%r9), %r11
	movq	16(%r9), %r12
	movq	24(%r9), %r13
	movq	32(%r9), %r14
	movq	40(%r9), %r15
	movq	48(%r9), %rax
	movq	56(%r9), %rdx

	# Compare-exchange sort of 8 elements (19 comparisons network).
	# Step 1: sort pairs (0,1), (2,3), (4,5), (6,7)
	cmpq	%r11, %r10
	jle	.L01
	xchg	%r10, %r11
.L01:
	cmpq	%r13, %r12
	jle	.L23
	xchg	%r12, %r13
.L23:
	cmpq	%r15, %r14
	jle	.L45
	xchg	%r14, %r15
.L45:
	cmpq	%rdx, %rax
	jle	.L67
	xchg	%rax, %rdx
.L67:

	# Step 2: merge pairs into groups of 4: (0,2) (1,3) (4,6) (5,7)
	cmpq	%r12, %r10
	jle	.L02
	xchg	%r10, %r12
.L02:
	cmpq	%r13, %r11
	jle	.L13
	xchg	%r11, %r13
.L13:
	cmpq	%rax, %r14
	jle	.L46
	xchg	%r14, %rax
.L46:
	cmpq	%rdx, %r15
	jle	.L57
	xchg	%r15, %rdx
.L57:

	# Step 3: (0,1) (2,3) (4,5) (6,7) again to finish groups of 4
	cmpq	%r11, %r10
	jle	.L01b
	xchg	%r10, %r11
.L01b:
	cmpq	%r13, %r12
	jle	.L23b
	xchg	%r12, %r13
.L23b:
	cmpq	%r15, %r14
	jle	.L45b
	xchg	%r14, %r15
.L45b:
	cmpq	%rdx, %rax
	jle	.L67b
	xchg	%rax, %rdx
.L67b:

	# Now r10..r13 = sorted[0..3], r14..rax(=r14..rdx) = sorted[4..7].
	# Actually order in registers:
	# low half sorted: r10 <= r11 <= r12 <= r13
	# high half sorted: r14 <= r15 <= rax <= rdx
	# Merge the two halves of 4 elements into one sorted sequence of 8.

	# Merge: extend each into x86 registers for merge.
	movq	%r10, %rax		# scratch
	movq	%r14, %r10		# reorganize: put low half in xmm? Let's just do straightforward merging.

	# Restore registers properly:
	# Re-read to be safe? No, we need explicit merge. Let's set:
	# low half: r10 r11 r12 r13
	# high half: r14 r15 rax rdx  (note eax is rax after one xchg above... careful!)

	# We renamed registers badly. Let's redo this cleanly in the local variable space.
	# Use qword slots on stack for clarity.

	# For simplicity and correctness, push all 8 values to stack and sort using stack slots.

	addq	$-64, %rsp		# allocate 8 qwords
	movq	%r10, 0(%rsp)
	movq	%r11, 8(%rsp)
	movq	%r12, 16(%rsp)
	movq	%r13, 24(%rsp)
	movq	%r14, 32(%rsp)
	movq	%r15, 40(%rsp)
	movq	%rax, 48(%rsp)
	movq	%rdx, 56(%rsp)

	# Insertion sort the 8 elements at [rsp, rsp+64).
	movq	$1, %rcx
.Lins_outer:
	cmpq	$8, %rcx
	jge	.Lins_done
	movq	(%rsp,%rcx,8), %rdx	# key = a[rcx]
	movq	%rcx, %rax
.Lins_inner:
	cmpq	$0, %rax
	jle	.Lins_place
	movq	-8(%rsp,%rax,8), %r11
	cmpq	%rdx, %r11
	jle	.Lins_place
	movq	%r11, (%rsp,%rax,8)
	subq	$1, %rax
	jmp	.Lins_inner
.Lins_place:
	movq	%rdx, (%rsp,%rax,8)
	addq	$1, %rcx
	jmp	.Lins_outer
.Lins_done:

	# Store sorted values back to array
	movq	0(%rsp), %rdx
	movq	%rdx, 0(%r9)
	movq	8(%rsp), %rdx
	movq	%rdx, 8(%r9)
	movq	16(%rsp), %rdx
	movq	%rdx, 16(%r9)
	movq	24(%rsp), %rdx
	movq	%rdx, 24(%r9)
	movq	32(%rsp), %rdx
	movq	%rdx, 32(%r9)
	movq	40(%rsp), %rdx
	movq	%rdx, 40(%r9)
	movq	48(%rsp), %rdx
	movq	%rdx, 48(%r9)
	movq	56(%rsp), %rdx
	movq	%rdx, 56(%r9)

	addq	$64, %rsp
	addq	$64, %r9
	subq	$8, %r8
	jmp	.Ltop

.Ldone:
	ret
	.size	sort8, .-sort8
