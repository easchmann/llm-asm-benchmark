	.text
	.globl	dot
	.type	dot, @function
dot:
	# ymm0 holds four partial sums.
	vxorpd	%ymm0, %ymm0, %ymm0

	# rax = n rounded down to a multiple of four; rcx = i.
	movq	%rdi, %rax
	andq	$-4, %rax
	xorl	%ecx, %ecx

	cmpq	%rax, %rcx
	jge	.Lreduce

.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvector_loop

.Lreduce:
	# Add the upper two lanes to the lower two lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the two remaining lanes, leaving the sum in xmm0[63:0].
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Process the remaining zero to three elements.
	cmpq	%rdi, %rcx
	jge	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
