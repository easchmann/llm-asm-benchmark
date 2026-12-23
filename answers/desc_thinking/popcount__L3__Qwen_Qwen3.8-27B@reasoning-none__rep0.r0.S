	.text
	.globl popcount
	.type popcount, @function

popcount:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = a (pointer to unsigned long array)
	# %rdx = counts (pointer to long array)

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = a
	movq	%rdx, %r14		# r14 = counts

	# Check if n == 0 (though spec says n >= 1, be safe)
	cmpq	$0, %r12
	je	L_done

	# We'll process elements one by one.
	# For each element, we can use a bit-twiddling algorithm or use
	# the BMI2 POPCNT if available, but since we can't assume BMI2,
	# we'll use a SWAR approach or a simple loop with POPCNT (which is SSE4.2, always available on modern x86-64).
	# Actually, POPCNT is an instruction available on all x86-64 processors from around 2008 onwards.
	# Let's use the popcnt instruction for each 64-bit value.

	movq	$0, %r15		# r15 = index i

L_loop:
	movq	(%r13, %r15, 8), %rax	# load a[i]
	movq	%rax, %rbx
	movq	%rbx, %r11
	# Use popcnt to count bits in rax, result in rbx
	popcntq %rbx, %rbx
	movq	%rbx, (%r14, %r15, 8)	# store counts[i]

	incq	%r15
	cmpq	%r12, %r15
	jl	L_loop

L_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size popcount, .-popcount
