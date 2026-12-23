	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n /* rdi */, double a /* xmm0 */,
#           const double *x /* rsi */, double *y /* rdx */)
axpy:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = (a, a, a, a); xmm0 = (a, a); low lane = a

	movq	%rdi, %r8			# r8 = n & -4: bound of the 4-wide main loop
	andq	$-4, %r8
	xorl	%ecx, %ecx			# rcx = i = 0 (element index)

	cmpq	%r8, %rcx			# skip main loop if fewer than 4 elements
	jae	.Ltail2

	.p2align	4
.Lloop:						# y[i..i+3] = a*x[i..i+3] + y[i..i+3]
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# a * x[i..i+3] (rounds once, no FMA)
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# store y[i..i+3]
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop

.Ltail2:					# one 128-bit step if (n & 2)
	testq	$2, %rdi
	je	.Ltail1
	vmovupd	(%rsi,%rcx,8), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vaddpd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx,%rcx,8)
	addq	$2, %rcx

.Ltail1:					# one scalar step if (n & 1)
	testq	$1, %rdi
	je	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)

.Ldone:
	vzeroupper				# avoid AVX/SSE transition penalty in caller
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
