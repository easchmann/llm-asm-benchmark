	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	# %rdi = n
	# %rsi = x
	# %rdx = y
	# Return value in %xmm0

	# Check if n == 0 (though spec says n >= 1, handle gracefully)
	movq	%rdi, %r8
	movq	%rsi, %r9      # r9 = x
	movq	%rdx, %rcx     # rcx = y

	# If n == 0, return 0.0
	cmpq	$0, %r8
	je	.Ldone_zero

	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0

	# Loop: accumulate x[i] * y[i]
	# We'll use a simple loop since n can be any value.
	# For better performance we could unroll, but correctness first.

.Lloop:
	movsd	(%r9), %xmm1
	mulsd	(%rcx), %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %r9
	addq	$8, %rcx
	decq	%r8
	jne	.Lloop

.Ldone_zero:
	ret

	.size dot, .-dot
