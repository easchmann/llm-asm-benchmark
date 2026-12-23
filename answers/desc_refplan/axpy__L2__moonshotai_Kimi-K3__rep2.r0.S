# axpy: y = a*x + y
# System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx

	.text
	.globl	axpy
	.type	axpy, @function
	.p2align	4
axpy:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = {a, a, a, a} (low lane also = a)
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (end of vector part)
	xorl	%ecx, %ecx		# i = 0

# Vector part: 4 doubles per iteration (AVX, 256-bit, unaligned)
	jmp	.Lvec_test
	.p2align	4
.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)	# y[i..i+3] = a*x[i..i+3] + y[i..i+3]
	addq	$4, %rcx
.Lvec_test:
	cmpq	%rax, %rcx
	jb	.Lvec_loop

# Scalar part: remaining n mod 4 elements (VEX-encoded scalar forms)
	jmp	.Lscal_test
	.p2align	4
.Lscal_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)	# y[i] = a*x[i] + y[i]
	addq	$1, %rcx
.Lscal_test:
	cmpq	%rdi, %rcx
	jb	.Lscal_loop

	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
