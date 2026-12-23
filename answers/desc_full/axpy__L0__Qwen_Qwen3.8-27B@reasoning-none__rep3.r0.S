	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# System V x86-64 calling convention:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (const double *)
	# rdx = y (double *)
	
	movq	%rdi, %r8		# r8 = n
	movsd	%xmm0, %xmm1		# xmm1 = a
	movq	%rsi, %r9		# r9 = x
	movq	%rdx, %r10		# r10 = y
	
	cmpq	$0, %r8
	je	.Ldone
	
.Lloop:
	movsd	(%r9), %xmm2		# xmm2 = x[i]
	mulsd	%xmm1, %xmm2		# xmm2 = a * x[i]
	addsd	(%r10), %xmm2		# xmm2 = a*x[i] + y[i]
	movsd	%xmm2, (%r10)		# y[i] = xmm2
	addq	$8, %r9
	addq	$8, %r10
	decq	%r8
	jne	.Lloop
	
.Ldone:
	ret

	.size	axpy, .-axpy
