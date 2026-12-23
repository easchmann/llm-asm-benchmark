	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Args: rdi = n, xmm0 = a, rsi = x, rdx = y

	# Broadcast scalar a into all 4 lanes of ymm0
	vbroadcastsd	%xmm0, %ymm0

	# r8 = vector bound v = n & -4 (largest multiple of 4 <= n)
	movq	%rdi, %r8
	andq	$-4, %r8

	# rax = index i = 0
	xorl	%eax, %eax

	# Skip the vector loop entirely when n < 4
	testq	%r8, %r8
	je	.Ltail_setup

	# Main loop: 4 doubles per iteration, i in [0, v)
.Lvec_loop:
	vmovupd	(%rsi,%rax,8), %ymm1	# ymm1 = x[i..i+3]
	vmovupd	(%rdx,%rax,8), %ymm2	# ymm2 = y[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	%ymm2, %ymm1, %ymm1	# ymm1 = a*x[i..i+3] + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rax,8)	# store y[i..i+3]
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvec_loop

.Ltail_setup:
	# rcx = tail count t = n - v (in 0..3); also correct when loop was
	# skipped because then rax = 0 = r8
	movq	%rdi, %rcx
	subq	%rax, %rcx
	je	.Ldone

	# Scalar tail: 1 double per iteration, exactly t times
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1	# xmm1 = a*x[i] + y[i]
	vmovsd	%xmm1, (%rdx,%rax,8)	# store y[i]
	incq	%rax
	decq	%rcx
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
