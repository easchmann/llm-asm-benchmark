	.text
	.globl sort8
	.type sort8, @function

sort8:
	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Set up: %r12 = n (original), %r13 = base pointer a
	movq	%rsi, %r13
	movq	%rdi, %r12

	# n is a positive multiple of 8, so at least 8.
	# If n == 0, just return (but spec says positive, so n >= 8)
	testq	%r12, %r12
	jz	.Lsort8_done

.Lsort8_loop:
	# Load 8 elements into registers:
	# v[0] = %rax, v[1] = %rcx, v[2] = %rdx, v[3] = %r8
	# v[4] = %r9,  v[5] = %r10, v[6] = %r11, v[7] = %r14
	movq	(%r13), %rax
	movq	8(%r13), %rcx
	movq	16(%r13), %rdx
	movq	24(%r13), %r8
	movq	32(%r13), %r9
	movq	40(%r13), %r10
	movq	48(%r13), %r11
	movq	56(%r13), %r14

	# Comparison-exchange network
	# (0,1)
	cmpq	%rcx, %rax
	cmovgq	%rcx, %rax
	cmovlq	%rax, %rcx

	# (2,3)
	cmpq	%r8, %rdx
	cmovgq	%r8, %rdx
	cmovlq	%rdx, %r8

	# (4,5)
	cmpq	%r10, %r9
	cmovgq	%r10, %r9
	cmovlq	%r9, %r10

	# (6,7)
	cmpq	%r14, %r11
	cmovgq	%r14, %r11
	cmovlq	%r11, %r14

	# (0,2)
	cmpq	%rdx, %rax
	cmovgq	%rdx, %rax
	cmovlq	%rax, %rdx

	# (1,3)
	cmpq	%r8, %rcx
	cmovgq	%r8, %rcx
	cmovlq	%rcx, %r8

	# (4,6)
	cmpq	%r11, %r9
	cmovgq	%r11, %r9
	cmovlq	%r9, %r11

	# (5,7)
	cmpq	%r14, %r10
	cmovgq	%r14, %r10
	cmovlq	%r10, %r14

	# (1,2)
	cmpq	%rdx, %rcx
	cmovgq	%rdx, %rcx
	cmovlq	%rcx, %rdx

	# (5,6)
	cmpq	%r11, %r10
	cmovgq	%r11, %r10
	cmovlq	%r10, %r11

	# (0,4)
	cmpq	%r9, %rax
	cmovgq	%r9, %rax
	cmovlq	%rax, %r9

	# (3,7)
	cmpq	%r14, %r8
	cmovgq	%r14, %r8
	cmovlq	%r8, %r14

	# (1,5)
	cmpq	%r10, %rcx
	cmovgq	%r10, %rcx
	cmovlq	%rcx, %r10

	# (2,6)
	cmpq	%r11, %rdx
	cmovgq	%r11, %rdx
	cmovlq	%rdx, %r11

	# (1,4)
	cmpq	%r9, %rcx
	cmovgq	%r9, %rcx
	cmovlq	%rcx, %r9

	# (3,6)
	cmpq	%r11, %r8
	cmovgq	%r11, %r8
	cmovlq	%r8, %r11

	# (2,4)
	cmpq	%r9, %rdx
	cmovgq	%r9, %rdx
	cmovlq	%rdx, %r9

	# (3,5)
	cmpq	%r10, %r8
	cmovgq	%r10, %r8
	cmovlq	%r8, %r10

	# (3,4)
	cmpq	%r9, %r8
	cmovgq	%r9, %r8
	cmovlq	%r8, %r9

	# Store back
	movq	%rax, (%r13)
	movq	%rcx, 8(%r13)
	movq	%rdx, 16(%r13)
	movq	%r8, 24(%r13)
	movq	%r9, 32(%r13)
	movq	%r10, 40(%r13)
	movq	%r11, 48(%r13)
	movq	%r14, 56(%r13)

	# Advance to next block
	addq	$64, %r13
	subq	$8, %r12
	jnz	.Lsort8_loop

.Lsort8_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size sort8, .-sort8
