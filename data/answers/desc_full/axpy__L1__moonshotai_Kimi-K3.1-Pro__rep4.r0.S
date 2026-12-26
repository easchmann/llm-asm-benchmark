	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	# rdi = n, xmm0 = a, rsi = x, rdx = y
	vbroadcastsd	%xmm0, %ymm1

	movq	%rdi, %rcx
	shrq	$2, %rcx
	jz	.Ltail

	.p2align	4
.Lvector_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rdx), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvector_loop

.Ltail:
	andq	$3, %rdi
	jz	.Ldone

	.p2align	4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
