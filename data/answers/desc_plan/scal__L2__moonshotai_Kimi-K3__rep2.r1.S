	.text
	.globl	scal
	.type	scal, @function
scal:
	# System V AMD64: rdi = n, xmm0 = a, rsi = x
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = {a, a, a, a}
	movq	%rdi, %rcx
	andq	$-4, %rcx			# n4 = n & -4 (largest multiple of 4 <= n)
	leaq	(%rsi,%rcx,8), %rdx		# rdx = x + 8*n4 (end of vector section)
	leaq	(%rsi,%rdi,8), %rax		# rax = x + 8*n  (end of array)

	# Vector main loop: 4 doubles (32 bytes) per iteration
	# NB: temp is ymm3, NOT ymm0 -- xmm0 must keep holding the scalar a
	cmpq	%rdx, %rsi
	jae	.Ltail_start			# skip if n4 == 0
.Lvec_loop:
	vmovupd	(%rsi), %ymm3			# load x[i..i+3]
	vmulpd	%ymm1, %ymm3, %ymm3		# scale by a
	vmovupd	%ymm3, (%rsi)			# store back
	addq	$32, %rsi			# advance 4 doubles
	cmpq	%rdx, %rsi
	jb	.Lvec_loop

.Ltail_start:
	# Scalar remainder loop: 0..3 doubles; xmm0 still holds a
	cmpq	%rax, %rsi
	jae	.Ldone				# skip if n is a multiple of 4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm2			# load x[i]
	vmulsd	%xmm0, %xmm2, %xmm2		# scale by a
	vmovsd	%xmm2, (%rsi)			# store back
	addq	$8, %rsi			# advance 1 double
	cmpq	%rax, %rsi
	jb	.Lscalar_loop

.Ldone:
	vzeroupper				# avoid SSE/AVX transition penalties
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
