	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y, result returned in xmm0
dot:
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = four partial sums = 0.0
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector loop bound)
	xorl	%ecx, %ecx			# i = 0
	cmpq	%rax, %rcx
	jae	.Lreduce			# skip vector loop if n < 4

.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# multiply by y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high two lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# fold onto low two lanes
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low lane = high lane of sum
	vaddsd	%xmm1, %xmm0, %xmm0		# total so far in low lane of xmm0

.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone				# done when i == n
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# multiply by y[i]
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper				# clear upper YMM state, keep xmm0
	ret

	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
