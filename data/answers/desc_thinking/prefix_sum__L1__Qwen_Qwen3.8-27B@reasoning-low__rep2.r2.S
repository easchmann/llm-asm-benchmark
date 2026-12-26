	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = a
	movq	%rdx, %r13		# r13 = out
	movq	%rdi, %r14		# r14 = n
	xorq	%r15, %r15		# r15 = s (running sum)

	# Number of pairs to process in the main loop
	movq	%r14, %rax
	shrq	$1, %rax

.Lpair_loop:
	testq	%rax, %rax
	jz	.Ltail

	# Load 2 elements
	movdqu	(%r12), %xmm0		# xmm0 = [a0, a1]
	movq	(%r12), %rcx		# rcx = a0
	movq	8(%r12), %r11		# r11 = a1

	# Compute local inclusive prefix: [a0, a0+a1]
	movdqu	%xmm0, %xmm1
	psrldq	$8, %xmm1		# xmm1 = [0, a0]
	paddd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0, a0+a1]

	# Add running sum to both lanes
	movq	%r15, %xmm1		# xmm1 = [s, 0]
	punpcklqdq %xmm1, %xmm1	# xmm1 = [s, s]
	paddd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0+s, a0+a1+s]

	# Store results
	movdqu	%xmm0, (%r13)

	# Update running sum
	addq	%rcx, %r15		# s += a0
	addq	%r11, %r15		# s += a1

	# Advance
	addq	$16, %r12
	addq	$16, %r13
	decq	%rax
	jmp	.Lpair_loop

.Ltail:
	# Handle the remaining single element if n is odd
	testq	$1, %r14
	jz	.Ldone

	movq	(%r12), %rax
	addq	%rax, %r15
	movq	%r15, (%r13)

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size prefix_sum, .-prefix_sum
