	.text
	.globl	dot
	.type	dot, @function
# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y;  result returned in xmm0.
dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = four partial sums = 0
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector limit)

	# Vector loop: four elements per iteration, unaligned loads.
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvec

	# Reduce ymm0 to a scalar in the low lane of xmm0.
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# low: lane0+lane2, high: lane1+lane3
	vpermilpd	$1, %xmm0, %xmm1	# swap lanes into xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# low lane = full sum

	# Scalar loop for the remaining n & 3 elements.
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
