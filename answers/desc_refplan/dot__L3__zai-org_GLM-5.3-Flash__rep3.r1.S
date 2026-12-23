# double dot(long n, const double *x, const double *y)
# System V AMD64: n in %rdi, x in %rsi, y in %rdx; result in %xmm0.
# AVX only (no AVX-512, no FMA), no calls, AT&T syntax, GNU assembler.

	.text
	.globl dot
	.type  dot, @function
dot:
	# %rax = n & -4 : number of elements handled by the vector loop
	movq	%rdi, %rax
	andq	$-4, %rax

	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane accumulator

	xorl	%ecx, %ecx		# i = 0
1:
	cmpq	%rax, %rcx
	jae	2f
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	1b
2:
	# Horizontal reduction of %ymm0 ([s0 s1 s2 s3])
	vextractf128	$1, %ymm0, %xmm1	# %xmm1 = [s2 s3]
	vaddpd	%xmm1, %xmm0, %xmm0	# [s0+s2  s1+s3]
	vunpckhpd %xmm0, %xmm0, %xmm1	# %xmm1 = [s1+s3  s1+s3]
	vaddsd	%xmm1, %xmm0, %xmm0	# total = (s0+s2) + (s1+s3)

	# Scalar tail
	movq	%rax, %rcx
3:
	cmpq	%rdi, %rcx
	jae	4f
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	3b
4:
	vzeroupper
	ret
	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
