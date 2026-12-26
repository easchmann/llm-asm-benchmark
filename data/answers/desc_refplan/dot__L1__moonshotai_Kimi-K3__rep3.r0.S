	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   result returned in xmm0
# Uses AVX 256-bit ops: 4 doubles per iteration, 4 partial sums,
# then a horizontal reduction, then a scalar tail loop.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = four partial sums = 0.0

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4

	xorl	%ecx, %ecx		# i = 0
	cmpq	%rax, %rcx
	jae	.Lreduce		# skip vector loop if fewer than 4 elements

	# vector loop: process x[i..i+3], y[i..i+3]
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate 4 products
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

	# reduce ymm0 (4 lanes) to a scalar in the low lane of xmm0
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper two lanes
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0 += lane2, lane1 += lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low lane = xmm0 lane1
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low lane = total of 4 lanes

	cmpq	%rdi, %rcx
	jae	.Ldone			# skip tail if n was a multiple of 4

	# scalar tail: remaining n mod 4 elements
.Lscalar:
	vmovsd	(%rsi,%rcx,8), %xmm1	# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0	# s += x[i] * y[i]
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar

.Ldone:
	vzeroupper			# clear upper YMM state (keeps xmm0)
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
