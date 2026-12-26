	.text
	.globl	dot
	.type	dot, @function

# double dot(long n /* rdi */, const double *x /* rsi */, const double *y /* rdx */)
# Returns x . y in xmm0.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = four zero partial sums
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4

	cmpq	%rax, %rcx
	jae	.Lreduce		# skip vector loop when n < 4

.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate lane-wise
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper two partial sums
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [s0+s2, s1+s3]
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low lane = s1+s3
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low lane = total of vector part

	cmpq	%rdi, %rcx
	jae	.Ldone			# skip scalar loop when i == n

.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# add to running sum
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper			# clear upper ymm bits, xmm0 (result) preserved
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
