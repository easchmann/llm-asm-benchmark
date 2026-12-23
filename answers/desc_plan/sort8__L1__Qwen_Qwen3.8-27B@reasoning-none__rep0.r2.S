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

	# rdi = n (count of longs)
	# rsi = a (pointer to array)
	movq	%rsi, %r12     # r12 = base pointer a
	movq	%rdi, %rcx     # rcx = n (loop counter, will be decremented by 8)

	# Each iteration sorts 8 elements, so we loop n/8 times
	# rcx starts at n, decremented by 8 each iteration

.Lloop:
	cmpq	$0, %rcx
	je	.Ldone

	# Load 8 consecutive 64-bit integers from r12
	movq	0(%r12),  %r13
	movq	8(%r12),  %r14
	movq	16(%r12), %r15
	movq	24(%r12), %r8
	movq	32(%r12), %r9
	movq	40(%r12), %r10
	movq	48(%r12), %r11
	movq	56(%r12), %rbx

	# Bitonic sort network for 8 elements
	# Elements: r13=a[0], r14=a[1], r15=a[2], r8=a[3], 
	#           r9=a[4], r10=a[5], r11=a[6], rbx=a[7]

	# Stage 1: Compare-exchange adjacent pairs
	# (0,1), (2,3), (4,5), (6,7) - sort each pair ascending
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

	# Stage 2: Compare-exchange to form bitonic sequences of size 4
	# (0,2), (1,3), (4,6), (5,7)
	# For the first half: (0,2) ascending, (1,3) ascending  
	# For the second half: (4,6) ascending, (5,7) ascending
	# Actually, for bitonic sort of 8, we need specific directions:
	# After stage 1, we have 4 sorted pairs.
	# Stage 2: compare (0,2), (1,3), (4,6), (5,7) with proper directions
	# The standard 8-element bitonic sort:
	#   (0,4), (1,5), (2,6), (3,7) - descending
	#   (0,2), (1,3), (4,6), (5,7) - ascending  
	#   (0,1), (2,3), (4,5), (6,7) - ascending
	# Wait, let me reconsider. The correct bitonic sort network for 8 elements:
	
	# Let me restart with the proper sequence:
	# After stage 1, pairs are sorted: 
	#   [min01, max01, min23, max23, min45, max45, min67, max67]
	# Stage 2: Compare (0,4), (1,5), (2,6), (3,7) - to form bitonic sequences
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

	# Stage 3: Compare (0,2), (1,3), (4,6), (5,7) - ascending
	cmpq	%r15, %r13
	cmovgq	%r15, %r13
	cmovleq %r13, %r15
	cmpq	%r8, %r14
	cmovgq	%r8, %r14
	cmovleq %r14, %r8
	cmpq	%r11, %r9
	cmovgq	%r11, %r9
	cmovleq %r9, %r11
	cmpq	%rbx, %r10
	cmovgq	%rbx, %r10
	cmovleq %r10, %rbx

	# Stage 4: Compare (0,1), (2,3), (4,5), (6,7) - ascending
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

	# Store the sorted values back
	movq	%r13,  0(%r12)
	movq	%r14,  8(%r12)
	movq	%r15,  16(%r12)
	movq	%r8,   24(%r12)
	movq	%r9,   32(%r12)
	movq	%r10,  40(%r12)
	movq	%r11,  48(%r12)
	movq	%rbx,  56(%r12)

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
