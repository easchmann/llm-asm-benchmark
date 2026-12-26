# double dot(long n, const double *x, const double *y)
# System V: n = rdi, x = rsi, y = rdx, result returned in xmm0
	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0: four-lane accumulator
	movq	%rdi, %rax		#
	andq	$-4, %rax		# rax = n & -4: count handled by vector loop
	xorq	%rcx, %rcx		# i = 0

	# ---- vector loop: process 4 doubles per iteration ----
1:
	cmpq	%rax, %rcx		# i < n & -4 ?
	jge	2f
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1 # x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate lanes
	addq	$4, %rcx
	jmp	1b
2:

	# ---- horizontal reduction of ymm0 into low lane of xmm0 ----
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = upper half of accumulator
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0: two remaining partial sums
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low lane = xmm0 high lane
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low lane = total of vector part

	# ---- scalar tail: remaining n mod 4 elements ----
3:
	cmpq	%rdi, %rcx		# i < n ?
	jge	4f
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1 # x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate scalar result
	incq	%rcx
	jmp	3b
4:

	vzeroupper			# clear upper YMM state (xmm0 preserved)
	ret				# result already in xmm0
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
