/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *   %rdx  = y
 *
 * Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1.
 * Uses AVX2 4-wide double operations with a scalar tail.
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = (a, a, a, a)
	xorl	%eax, %eax			# i = 0
	movq	%rdi, %rcx
	andq	$-4, %rcx			# rcx = n rounded down to a multiple of 4
	je	.Ltail_test			# n < 4: skip the SIMD loop

	.p2align	4
.Lsimd_loop:
	vmovupd	(%rsi,%rax,8), %ymm2		# ymm2 = x[i..i+3]
	vmulpd	%ymm1, %ymm2, %ymm2		# ymm2 = a * x[i..i+3]
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2	# ymm2 = a*x[i..i+3] + y[i..i+3]
	vmovupd	%ymm2, (%rdx,%rax,8)		# store y[i..i+3]
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lsimd_loop

.Ltail_test:
	cmpq	%rdi, %rax
	jae	.Ldone				# no remaining elements

	.p2align	4
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm2		# xmm2 = x[i]
	vmulsd	%xmm0, %xmm2, %xmm2		# xmm2 = a * x[i]
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2	# xmm2 = a*x[i] + y[i]
	vmovsd	%xmm2, (%rdx,%rax,8)		# store y[i]
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
