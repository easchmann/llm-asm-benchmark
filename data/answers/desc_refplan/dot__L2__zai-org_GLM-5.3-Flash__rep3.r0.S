# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# GNU assembler, AT&T syntax, Linux.

	.text
	.globl	dot
	.type	dot, @function
dot:
	# ymm0 = vector accumulator (four partial sums), cleared
	vxorps	%ymm0, %ymm0, %ymm0

	# rax = n & -4   (number of elements handled in the vector loop)
	movq	%rdi, %rax
	andq	$-4, %rax

	# rcx = element index i
	xorl	%ecx, %ecx

	.Lvector_loop:
		cmpq	%rax, %rcx
		jae	.Lreduce
		# ymm1 = x[i..i+3]
		vmovupd	(%rsi,%rcx,8), %ymm1
		# ymm1 = x[i..i+3] * y[i..i+3]
		vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
		# accumulate
		vaddpd	%ymm1, %ymm0, %ymm0
		addq	$4, %rcx
		jmp	.Lvector_loop

	.Lreduce:
	# Fold the two 256-bit halves into one double in xmm0.
	# xmm0 low  = lanes 0,1 ; ymm0 high = lanes 2,3
	vextractf128	$1, %ymm0, %xmm1
	# lanes: (0+2), (1+3)
	vaddpd	%xmm1, %xmm0, %xmm0
	# xmm1 = high lane of xmm0 = (1+3)
	vunpckhpd	%xmm0, %xmm0, %xmm1
	# xmm0 low = (0+2)+(1+3)
	vaddsd	%xmm1, %xmm0, %xmm0

	# Scalar tail: handle the last n mod 4 elements (all of them if n < 4).
	.Lscalar_loop:
		cmpq	%rdi, %rcx
		jae	.Ldone
		vmovsd	(%rsi,%rcx,8), %xmm1
		vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
		vaddsd	%xmm1, %xmm0, %xmm0
		incq	%rcx
		jmp	.Lscalar_loop

	.Ldone:
	# Result is in the low lane of xmm0.
	vzeroupper
	ret

	.size	dot, .-dot
