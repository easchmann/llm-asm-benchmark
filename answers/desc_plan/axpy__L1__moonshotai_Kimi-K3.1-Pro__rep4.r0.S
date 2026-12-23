	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Broadcast the low double of XMM0 to all four lanes of YMM0.
	vmovddup	%xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	# RAX = n / 4, RCX = n % 4.
	movq	%rdi, %rax
	shrq	$2, %rax
	movq	%rdi, %rcx
	andq	$3, %rcx

	testq	%rax, %rax
	je	.Ltail_check

	.p2align	4
.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jne	.Lvector_loop

.Ltail_check:
	testq	%rcx, %rcx
	je	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
