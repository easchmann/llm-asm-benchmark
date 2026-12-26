	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns sum of x[i]*y[i] in xmm0

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = four zero partial sums
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%ecx, %ecx		# i = 0

	cmpq	%rax, %rcx
	jae	.Lreduce		# skip vector part if fewer than 4 elements

.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate the four products
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Lreduce:
	# fold the four 64-bit lanes of ymm0 into the low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes 0,1 hold lane0+lane2, lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low lane = lane1+lane3
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low lane = full vector sum

	cmpq	%rdi, %rcx
	jae	.Ldone			# skip scalar part if i == n

.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# add to total
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper			# clear upper state, preserve xmm0
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
