	.text
	.globl scal
	.type scal, @function
scal:
	# Args: rdi = n, xmm0 = a, rdx = x (pointer)
	# x has n doubles, update in place: x[i] = a * x[i]

	movapd	%xmm0, %xmm1   # xmm1 = a
	movq	%rdi, %r8      # r8 = n
	movq	%rdx, %r9      # r9 = current pointer to x[i]

	# Handle n=0 (though spec says n>=1, be safe)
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
