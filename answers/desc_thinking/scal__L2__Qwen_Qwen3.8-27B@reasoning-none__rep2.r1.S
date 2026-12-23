	.text
	.globl scal
	.type scal, @function
scal:
	# System V ABI:
	#   rdi = n
	#   rsi = a (double passed in memory? No, doubles are passed in XMM registers)
	#   Actually for C: double a is passed in %xmm0
	#   rdx = x (pointer)
	
	# Wait, let me re-check the System V calling convention for x86-64:
	# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
	# FP/SIMD args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# So for: void scal(long n, double a, double *x)
	#   n (long) -> rdi
	#   a (double) -> xmm0
	#   x (double*) -> rsi
	#
	# The previous answer incorrectly assumed x was in rdx!

	# Correct mapping:
	# rdi = n
	# xmm0 = a
	# rsi = x

	movapd	%xmm0, %xmm1   # xmm1 = a (save a, since we may clobber xmm0)
	movq	%rdi, %r8      # r8 = n
	movq	%rsi, %r9      # r9 = current pointer to x[i]

	# Handle n <= 0 case (though spec says n >= 1)
	testq	%r8, %r8
	jle	.Lscal_ret

.Lscal_loop:
	movsd	(%r9), %xmm2    # load x[i]
	mulsd	%xmm1, %xmm2   # x[i] *= a
	movsd	%xmm2, (%r9)   # store back
	addq	$8, %r9         # advance pointer
	decq	%r8             # n--
	jne	.Lscal_loop

.Lscal_ret:
	ret

	.size scal, .-scal
