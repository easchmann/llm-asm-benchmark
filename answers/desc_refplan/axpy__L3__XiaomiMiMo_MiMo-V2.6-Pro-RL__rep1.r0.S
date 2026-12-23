/* axpy(long n, double a, const double *x, double *y)
   System V AMD64: n=rdi, a=xmm0, x=rsi, y=rdx. y[i] += a*x[i] in place.
   Uses AVX (256-bit, 4 doubles per vector) plus scalar tails. */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a a a a] (low lane = a)

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3, end of vector part
	xorl	%ecx, %ecx			# i = 0

	.p2align 4,,15
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lscalar			# skip if n < 4
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3] (unaligned)
	vmulpd	%ymm0, %ymm1, %ymm1		# a * x[i..i+3]  (no FMA allowed)
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# store back to y (unaligned)
	addq	$4, %rcx
	jmp	.Lvec

	.p2align 4,,15
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone				# tail may be empty
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	# a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# y[i] = ...
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
