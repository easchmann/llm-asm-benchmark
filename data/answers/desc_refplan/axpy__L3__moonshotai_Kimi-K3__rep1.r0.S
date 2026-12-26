	.text
	.globl	axpy
	.type	axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#   computes y[i] = a * x[i] + y[i] for i in [0, n)
#   rcx = i, rax = n & -4 (end of vector part), ymm0 = {a,a,a,a}

axpy:
	vbroadcastsd	%xmm0, %ymm0		# broadcast a into all 4 lanes (AVX2)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to a multiple of 4
	xorl	%ecx, %ecx			# i = 0

	# Vector part: 4 doubles per iteration (unaligned accesses)
1:	cmpq	%rax, %rcx
	jge	2f
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# store y[i..i+3]
	addq	$4, %rcx
	jmp	1b
2:
	# Scalar part: remaining n % 4 elements
3:	cmpq	%rdi, %rcx
	jge	4f
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# store y[i]
	incq	%rcx
	jmp	3b
4:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
