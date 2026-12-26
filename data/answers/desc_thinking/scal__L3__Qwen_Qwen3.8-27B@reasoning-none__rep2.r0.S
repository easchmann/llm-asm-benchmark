	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V AMD64 ABI:
	#   %rdi = n
	#   %xmm0 = a (double)
	#   %rsi = x (pointer to double array)
	#
	# We need to multiply every element x[i] by a, in place.

	movq	%rdi, %rcx		# rcx = n (loop counter)
	# x is in %rsi
	# a is in %xmm0

	# We'll do a simple loop. To keep it simple and correct,
	# we handle one double at a time.
	# But we can also unroll or use multiple loads/stores.
	# For simplicity and clarity, let's do a basic loop.

	testq	%rcx, %rcx
	je	.Ldone

.Lloop:
	movsd	(%rsi), %xmm1		# load x[i] into xmm1
	mulsd	%xmm0, %xmm1		# xmm1 = x[i] * a
	movsd	%xmm1, (%rsi)		# store back to x[i]
	addq	$8, %rsi		# advance pointer by 8 (size of double)
	decq	%rcx
	jnz	.Lloop

.Ldone:
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
