	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y, result returned in xmm0
dot:
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = four zero partial sums
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to a multiple of 4
	xorl	%ecx, %ecx			# i = 0

	# Vector loop: process 4 elements per iteration
	cmpq	%rax, %rcx
	jae	.Lreduce
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate lane-wise
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

	# Horizontal reduction of ymm0 into the low lane of xmm0
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper two lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0: lane0+lane2, lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low lane = high lane of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low lane = total so far

	# Scalar loop: handle remaining n % 4 elements
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper				# clear upper ymm state, xmm0 preserved
	ret

	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
