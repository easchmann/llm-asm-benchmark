	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# rdi = n, xmm0 = a, rsi = x, rdx = y
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to multiple of 4
	xorl	%ecx, %ecx			# rcx = i = 0

	# Vector loop: process 4 doubles per iteration, while i < (n & -4)
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1		# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i..i+3]
	vmovupd	(%rdx,%rcx,8), %ymm2		# ymm2 = y[i..i+3]
	vaddpd	%ymm2, %ymm1, %ymm1		# ymm1 = a*x[i..i+3] + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# store back to y
	addq	$4, %rcx
	jmp	.Lvec

	# Scalar loop: handle the remaining n mod 4 elements (i goes to n)
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# xmm1 = a * x[i]
	vmovsd	(%rdx,%rcx,8), %xmm2		# xmm2 = y[i]
	vaddsd	%xmm2, %xmm1, %xmm1		# xmm1 = a*x[i] + y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# store back to y
	addq	$1, %rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
