# double dot(long n, const double *x, const double *y)
# System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.

	.text
	.globl	dot
	.type	dot, @function
dot:
	xorpd	%xmm0, %xmm0		# s = 0.0
	xorl	%ecx, %ecx		# i = 0 (zero-extends to %rcx)
	testq	%rdi, %rdi
	jle	.Ldone			# n <= 0: return 0.0 (n >= 1 per spec, but be safe)

.Lloop:
	movsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	mulsd	(%rdx,%rcx,8), %xmm1	# xmm1 = x[i] * y[i]
	addsd	%xmm1, %xmm0		# s += x[i] * y[i]
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
