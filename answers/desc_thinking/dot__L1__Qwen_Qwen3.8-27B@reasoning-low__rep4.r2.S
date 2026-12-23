	.globl dot
	.type dot, @function

dot:
	# %rdi = n, %rsi = x, %rdx = y
	movq	%rdi, %rcx
	andq	$1, %rcx		# rcx = n & 1 (remainder: 0 or 1)
	shrq	$1, %rdi		# rdi = n >> 1 (pairs to process)

	xorpd	%xmm0, %xmm0

.Lmain:
	movupd	(%rsi), %xmm1
	mulupd	(%rdx), %xmm1
	addpd	%xmm1, %xmm0
	addq	$16, %rsi
	addq	$16, %rdx
	decq	%rdi
	jnz	.Lmain

	# Horizontal sum: xmm0 = [sum_even, sum_odd]
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0

	# Handle remainder (at most 1 element)
	testq	%rcx, %rcx
	je	.Ldone

	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0

.Ldone:
	ret

.size dot, .-dot
