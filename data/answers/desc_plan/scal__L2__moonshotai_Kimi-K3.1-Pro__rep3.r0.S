	.text
	.globl	scal
	.type	scal, @function
scal:
	# Q = n / 4, R = n % 4
	movq	%rdi, %rax
	shrq	$2, %rax
	movq	%rdi, %rdx
	andq	$3, %rdx

	# Broadcast a to all four lanes while retaining a in XMM0's low lane.
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	testq	%rax, %rax
	je	.Ltail_test

.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rax
	jne	.Lvector_loop

.Ltail_test:
	testq	%rdx, %rdx
	je	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
