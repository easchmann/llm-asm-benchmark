	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# System V: n -> rdi, x -> rsi, y -> rdx, a -> xmm0
	vbroadcastsd	%xmm0, %ymm0		# a in all 4 lanes; lane 0 still holds a
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3  (end of the vector part)
	xorl	%ecx, %ecx			# i = 0

	.p2align 4
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1		# a * x[i..i+3]
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	# + y[i..i+3]
	vmovupd	%ymm1, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
