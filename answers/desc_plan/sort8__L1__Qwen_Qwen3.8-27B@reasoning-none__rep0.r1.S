	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n
	# rsi = a
	movq	%rsi, %r12     # r12 = base pointer a
	movq	%rdi, %rcx     # rcx = n (loop counter)

.Lloop:
	cmpq	$0, %rcx
	je	.Ldone

	# Load 8 consecutive 64-bit integers
	movq	0(%r12),  %r13
	movq	8(%r12),  %r14
	movq	16(%r12), %r15
	movq	24(%r12), %r8
	movq	32(%r12), %r9
	movq	40(%r12), %r10
	movq	48(%r12), %r11
	movq	56(%r12), %rbx

	# Sort these 8 values using a sort network
	# Bitonic sort network for 8 elements:
	# Stage 1: sort pairs (0,1), (2,3), (4,5), (6,7)
	# Stage 2: merge into 4 sorted: (0,2), (1,3), (4,6), (5,7) with specific directions
	# Stage 3: merge into 8 sorted: (0,4), (1,5), (2,6), (3,7)

	# Define a compare-exchange macro-like pattern:
	# If a > b, swap a and b.

	# Helper: cmp_exch (a, b) -> if a > b, swap
	# We'll inline each one.

	# Stage 1: (r13, r14), (r15, r8), (r9, r10), (r11, rbx)
	cmpq	%r14, %r13
	cmovgq	%r14, %r13
	cmovleq %r13, %r14
	cmpq	%r8, %r15
	cmovgq	%r8, %r15
	cmovleq %r15, %r8
	cmpq	%r10, %r9
	cmovgq	%r10, %r9
	cmovleq %r9, %r10
	cmpq	%rbx, %r11
	cmovgq	%rbx, %r11
	cmovleq %r11, %rbx

	# Stage 2: merge pairs into groups of 4
	# (0,2): compare r13 with r15, if r13 > r15 swap
	# (1,3): compare r14 with r8, if r14 < r8 swap (reverse direction for bitonic)
	# (4,6): compare r9 with r11, if r9 > r11 swap
	# (5,7): compare r10 with rbx, if r10 < rbx swap (reverse direction)

	cmpq	%r15, %r13
	cmovgq	%r15, %r13
	cmovleq %r13, %r15

	cmpq	%r8, %r14
	cmovlq	%r8, %r14
	cmovgeq %r14, %r8

	cmpq	%r11, %r9
	cmovgq	%r11, %r9
	cmovleq %r9, %r11

	cmpq	%rbx, %r10
	cmovlq	%rbx, %r10
	cmovgeq %r10, %rbx

	# Stage 3: merge the two groups of 4
	# (0,4): compare r13 with r9, if r13 > r9 swap
	# (1,5): compare r14 with r10, if r14 > r10 swap
	# (2,6): compare r15 with r11, if r15 > r11 swap
	# (3,7): compare r8 with rbx, if r8 > rbx swap

	cmpq	%r9, %r13
	cmovgq	%r9, %r13
	cmovleq %r13, %r9

	cmpq	%r10, %r14
	cmovgq	%r10, %r14
	cmovleq %r14, %r10

	cmpq	%r11, %r15
	cmovgq	%r11, %r15
	cmovleq %r15, %r11

	cmpq	%rbx, %r8
	cmovgq	%rbx, %r8
	cmovleq %r8, %rbx

	# Store the sorted values back
	movq	%r13, 0(%r12)
	movq	%r14, 8(%r12)
	movq	%r15, 16(%r12)
	movq	%r8,  24(%r12)
	movq	%r9,  32(%r12)
	movq	%r10, 40(%r12)
	movq	%r11, 48(%r12)
	movq	%rbx, 56(%r12)

	addq	$64, %r12    # Advance pointer by 8 * 8 = 64 bytes
	subq	$8, %rcx     # Decrement counter by 8
	jmp	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	popq	%rbp
	ret

	.size sort8, .-sort8
