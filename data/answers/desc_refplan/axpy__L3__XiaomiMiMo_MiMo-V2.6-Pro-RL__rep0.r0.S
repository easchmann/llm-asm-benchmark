	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# System V ABI:  n = rdi, a = xmm0, x = rsi, y = rdx  (y is read/write)
	# rcx = index i, rax = end of the vector part (n & ~3)
	# ymm0 = a broadcast to all four double lanes (low lane still a)

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a, a, a, a]
	xorl	%ecx, %ecx			# i = 0 (also zero-extends to rcx)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3

	.p2align 4
.Lvector:
	cmpq	%rax, %rcx			# while (i < n & ~3)
	jae	.Lscalar

	vmovupd	(%rsi,%rcx,8), %ymm1		# ymm1 = x[i .. i+3]   (unaligned)
	vmulpd	%ymm0, %ymm1, %ymm1		# ymm1 = a * x[i .. i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = y[i .. i+3] + a*x[...]
	vmovupd	%ymm1, (%rdx,%rcx,8)		# y[i .. i+3] = ymm1

	addq	$4, %rcx
	jmp	.Lvector

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx			# while (i < n)
	jae	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm1		# xmm1 = x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# xmm1 = a * x[i]   (xmm0 low lane = a)
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = y[i] + a*x[i]
	vmovsd	%xmm1, (%rdx,%rcx,8)		# y[i] = xmm1

	addq	$1, %rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
